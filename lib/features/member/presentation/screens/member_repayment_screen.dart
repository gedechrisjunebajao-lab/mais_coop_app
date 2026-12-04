import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../app/dependency_injection.dart';
import '../../../../app/router.dart' show performSafeLogout;
import '../../../../core/network/api_exception.dart';
import '../../../../core/policy/clasecco_policy.dart';
import '../../domain/entities/member_workspace_entities.dart';
import '../../domain/repositories/member_repository.dart';

class MemberRepaymentScreen extends StatefulWidget {
  final bool isActive;
  final int refreshToken;

  const MemberRepaymentScreen({
    super.key,
    this.isActive = true,
    this.refreshToken = 0,
  });

  @override
  State<MemberRepaymentScreen> createState() => _MemberRepaymentScreenState();
}

class _MemberRepaymentScreenState extends State<MemberRepaymentScreen> {
  bool _loading = true;
  String? _error;
  String _searchQuery = '';
  String _filterType = 'all';
  List<MemberRepaymentRecord> _records = const [];
  List<MemberLoanApplication> _applications = const [];

  @override
  void initState() {
    super.initState();
    if (widget.isActive) _loadRepayments();
  }

  @override
  void didUpdateWidget(covariant MemberRepaymentScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isActive &&
        (!oldWidget.isActive ||
            widget.refreshToken != oldWidget.refreshToken)) {
      _loadRepayments();
    }
  }

  Future<void> _loadRepayments() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final repository = sl<MemberRepository>();
      final records = await repository.getRepayments();
      final applications = await repository.getApplications();
      if (!mounted) return;
      setState(() {
        _records = records;
        _applications = applications;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
      if (error is ApiException && error.statusCode == 401) {
        await performSafeLogout(context);
      }
    }
  }

  List<MemberRepaymentRecord> get _filteredRecords => _records.where((record) {
    final matchesType = switch (_filterType) {
      'all' => true,
      'overdue' => record.status.toLowerCase() == 'overdue',
      _ => record.type == _filterType,
    };
    final query = _searchQuery.toLowerCase();
    final matchesSearch =
        query.isEmpty ||
        record.referenceNumber.toLowerCase().contains(query) ||
        record.loanId.toLowerCase().contains(query) ||
        record.status.toLowerCase().contains(query) ||
        record.paymentMethod.toLowerCase().contains(query);
    return matchesType && matchesSearch;
  }).toList();

  List<MemberLoanApplication> get _activeLoans => _applications.where((loan) {
    final status = loan.status;
    return (status == 'Active' || status == 'Overdue') &&
        loan.releaseDate != null &&
        loan.releasedAmount > 0 &&
        loan.remainingBalance > 0;
  }).toList();

  int _pendingVerificationCentsFor(String loanId) {
    return _records
        .where(
          (record) =>
              record.type == 'payment' &&
              record.loanId == loanId &&
              (record.status == 'Pending' ||
                  record.status == 'For Verification'),
        )
        .fold<int>(0, (sum, r) => sum + ClaseccoSecurity.toCents(r.amount));
  }

  int get _totalPendingVerificationCents => _records
      .where(
        (record) =>
            record.type == 'payment' &&
            (record.status == 'Pending' || record.status == 'For Verification'),
      )
      .fold<int>(0, (sum, r) => sum + ClaseccoSecurity.toCents(r.amount));

  @override
  Widget build(BuildContext context) {
    final totalOutstandingCents = _activeLoans.fold<int>(
      0,
      (sum, loan) =>
          sum +
          ClaseccoSecurity.toCents(
            loan.remainingBalance > 0
                ? loan.remainingBalance
                : loan.releasedAmount,
          ),
    );
    final pendingCents = _totalPendingVerificationCents;

    return SafeArea(
      child: RefreshIndicator(
        onRefresh: _loadRepayments,
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            const Text(
              'Repayments',
              style: TextStyle(
                fontFamily: 'Outfit',
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: Color(0xFF172014),
              ),
            ),
            const SizedBox(height: 6),
            const Text(
              'CLASECCO billing schedules, verified postings, and protected payment submissions.',
              style: TextStyle(
                fontFamily: 'Open Sans',
                fontSize: 13,
                color: Color(0xFF4C5549),
              ),
            ),
            const SizedBox(height: 12),
            if (!_loading && _error == null && _activeLoans.isNotEmpty) ...[
              _buildBillingSecurityBanner(totalOutstandingCents, pendingCents),
              const SizedBox(height: 12),
            ],
            if (!_loading && _error == null) ...[
              if (_activeLoans.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'No active released loans. Pending applications are not shown as active loans.',
                    ),
                  ),
                )
              else ...[
                const Text(
                  'Active released loans',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
                const SizedBox(height: 8),
                ..._activeLoans.map(_buildActiveLoanCard),
                const SizedBox(height: 12),
              ],
            ],
            TextField(
              onChanged: (value) => setState(() => _searchQuery = value),
              decoration: InputDecoration(
                hintText: 'Search reference, loan, or status',
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              children: [
                _buildFilterChip('All', 'all'),
                _buildFilterChip('Schedules', 'schedule'),
                _buildFilterChip('Payments', 'payment'),
                _buildFilterChip('Overdue', 'overdue'),
              ],
            ),
            const SizedBox(height: 12),
            if (_loading)
              const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: CircularProgressIndicator(),
                ),
              )
            else if (_error != null)
              _buildMessage(
                Icons.error_outline,
                'Repayment records could not be loaded.\n$_error',
                action: TextButton(
                  onPressed: _loadRepayments,
                  child: const Text('Retry'),
                ),
              )
            else if (_filteredRecords.isEmpty)
              _buildMessage(
                Icons.receipt_long_outlined,
                _records.isEmpty
                    ? 'No repayment schedules or payments are recorded.'
                    : 'No records match the selected filter.',
              )
            else ...[
              Text(
                '${_filteredRecords.length} records',
                style: const TextStyle(color: Color(0xFF70796D)),
              ),
              const SizedBox(height: 8),
              ..._filteredRecords.map(_buildRecordCard),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildBillingSecurityBanner(
    int totalOutstandingCents,
    int pendingCents,
  ) {
    final availableCents = max(totalOutstandingCents - pendingCents, 0);
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF0FDF4),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF86EFAC)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.shield_outlined, size: 18, color: Color(0xFF166534)),
              SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Protected Ledger & Billing Summary',
                  style: TextStyle(
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF166534),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          _detail(
            'Total outstanding',
            ClaseccoSecurity.formatPeso(
              ClaseccoSecurity.fromCents(totalOutstandingCents),
            ),
          ),
          _detail(
            'Pending verification',
            ClaseccoSecurity.formatPeso(
              ClaseccoSecurity.fromCents(pendingCents),
            ),
          ),
          _detail(
            'Available payable',
            ClaseccoSecurity.formatPeso(
              ClaseccoSecurity.fromCents(availableCents),
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            '5-day grace period applies. Balances update only after Cashier & Bookkeeper posting. Monthly billing includes ₱100 Share + ₱100 Savings build-up.',
            style: TextStyle(fontSize: 11.5, color: Color(0xFF166534)),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String label, String type) {
    final selected = _filterType == type;
    return ChoiceChip(
      label: Text(label),
      selected: selected,
      onSelected: (_) => setState(() => _filterType = type),
      selectedColor: const Color(0xFFEFF8E9),
    );
  }

  Widget _buildActiveLoanCard(MemberLoanApplication loan) {
    final outstanding = loan.remainingBalance > 0
        ? loan.remainingBalance
        : loan.releasedAmount;
    final outstandingCents = ClaseccoSecurity.toCents(outstanding);
    final pendingCents = _pendingVerificationCentsFor(loan.id);
    final availableCents = max(outstandingCents - pendingCents, 0);
    final totalRepayment = _totalRepaymentFor(loan.id);
    final rule = ClaseccoLoanCalculator.resolveRule(loan.productName);
    final isOverdue = loan.status == 'Overdue';

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    loan.productName,
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: isOverdue
                        ? const Color(0xFFFEE2E2)
                        : const Color(0xFFEFF8E9),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    loan.status,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: isOverdue
                          ? const Color(0xFFB91C1C)
                          : const Color(0xFF2A7C13),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            _detail('Loan', loan.id),
            _detail(
              'Released amount',
              '₱${loan.releasedAmount.toStringAsFixed(2)}',
            ),
            _detail('Outstanding', '₱${outstanding.toStringAsFixed(2)}'),
            if (pendingCents > 0)
              _detail(
                'Pending verify',
                '₱${ClaseccoSecurity.fromCents(pendingCents).toStringAsFixed(2)}',
              ),
            _detail(
              'Max payable now',
              '₱${ClaseccoSecurity.fromCents(availableCents).toStringAsFixed(2)}',
            ),
            if (totalRepayment != null)
              _detail(
                'Total repayment',
                '₱${totalRepayment.toStringAsFixed(2)}',
              ),
            _detail('Term', '${loan.loanTerm} months'),
            _detail(
              'Late penalty',
              '${(rule.latePenaltyMonthly * 100).toStringAsFixed(0)}%/mo after 5-day grace',
            ),
            if (loan.nextDueDate != null)
              _detail('Next due', _formatDate(loan.nextDueDate!)),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton(
                onPressed: availableCents <= 0
                    ? null
                    : () => _openRepaymentOptions(
                          loan,
                          ClaseccoSecurity.fromCents(availableCents),
                          pendingCents,
                        ),
                child: Text(
                  availableCents <= 0
                      ? 'Full balance pending verification'
                      : 'Choose repayment',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _openRepaymentOptions(
    MemberLoanApplication loan,
    double maxPayable,
    int pendingCents,
  ) async {
    final customController = TextEditingController();
    final maxPayableCents = ClaseccoSecurity.toCents(maxPayable);
    // Hoisted outside StatefulBuilder so user selections persist across rebuilds.
    var selectedAmountCents = 0;
    var selectedLabel = '';
    var paymentMethod = ClaseccoPolicyConstants.allowedPaymentMethods.first;
    var submitting = false;
    final idempotencyKey = ClaseccoSecurity.generateIdempotencyKey();

    try {
      final scheduledRecords =
          _records
              .where(
                (record) =>
                    record.loanId == loan.id &&
                    record.type == 'schedule' &&
                    record.status != 'Paid' &&
                    (record.remainingAmount ?? record.amount) > 0,
              )
              .toList()
            ..sort(
              (a, b) => (a.date ?? DateTime(9999)).compareTo(
                b.date ?? DateTime(9999),
              ),
            );
      final scheduled =
          scheduledRecords.isEmpty ? null : scheduledRecords.first;
      final rawScheduledCents = ClaseccoSecurity.toCents(
        scheduled?.remainingAmount ?? scheduled?.amount ?? 0,
      );
      final scheduledCents = min(rawScheduledCents, maxPayableCents);

      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        showDragHandle: true,
        builder: (sheetContext) => SafeArea(
          child: StatefulBuilder(
            builder: (context, setSheetState) {
              return Padding(
                padding: EdgeInsets.only(
                  left: 20,
                  right: 20,
                  top: 8,
                  bottom: MediaQuery.viewInsetsOf(context).bottom + 20,
                ),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Repayment for ${loan.productName}',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 6),
                      Text(
                        pendingCents > 0
                            ? 'Available limit after ₱${ClaseccoSecurity.fromCents(pendingCents).toStringAsFixed(2)} pending: ₱${maxPayable.toStringAsFixed(2)}'
                            : 'Maximum permitted repayment: ₱${maxPayable.toStringAsFixed(2)}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: Color(0xFF4C5549),
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (scheduledCents > 0)
                        ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            selectedLabel == 'Scheduled payment'
                                ? Icons.radio_button_checked
                                : Icons.radio_button_off,
                            color: const Color(0xFF2A7C13),
                          ),
                          title: const Text('Scheduled payment'),
                          subtitle: Text(
                            '₱${ClaseccoSecurity.fromCents(scheduledCents).toStringAsFixed(2)}',
                          ),
                          onTap: submitting
                              ? null
                              : () => setSheetState(() {
                                    selectedAmountCents = scheduledCents;
                                    selectedLabel = 'Scheduled payment';
                                  }),
                        ),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          selectedLabel == 'Full payment'
                              ? Icons.radio_button_checked
                              : Icons.radio_button_off,
                          color: const Color(0xFF2A7C13),
                        ),
                        title: const Text('Full remaining payable'),
                        subtitle: Text('₱${maxPayable.toStringAsFixed(2)}'),
                        onTap: submitting
                            ? null
                            : () => setSheetState(() {
                                  selectedAmountCents = maxPayableCents;
                                  selectedLabel = 'Full payment';
                                }),
                      ),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(
                          selectedLabel == 'Custom payment'
                              ? Icons.radio_button_checked
                              : Icons.radio_button_off,
                          color: const Color(0xFF2A7C13),
                        ),
                        title: const Text('Custom payment'),
                        subtitle: const Text(
                          'Enter a valid amount (max 2 decimal places)',
                        ),
                        onTap: submitting
                            ? null
                            : () => setSheetState(() {
                                  selectedAmountCents = 0;
                                  selectedLabel = 'Custom payment';
                                }),
                      ),
                      if (selectedLabel == 'Custom payment')
                        TextField(
                          controller: customController,
                          enabled: !submitting,
                          keyboardType: const TextInputType.numberWithOptions(
                            decimal: true,
                          ),
                          inputFormatters: [
                            FilteringTextInputFormatter.allow(
                              RegExp(r'^\d*\.?\d{0,2}'),
                            ),
                          ],
                          onChanged: (_) => setSheetState(() {}),
                          decoration: InputDecoration(
                            labelText: 'Payment amount',
                            hintText: '0.00',
                            helperText:
                                'Up to ₱${maxPayable.toStringAsFixed(2)}',
                            prefixText: '₱ ',
                            border: const OutlineInputBorder(),
                          ),
                        ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String>(
                        initialValue: paymentMethod,
                        decoration: const InputDecoration(
                          labelText: 'Payment method',
                          border: OutlineInputBorder(),
                        ),
                        items: ClaseccoPolicyConstants.allowedPaymentMethods
                            .map(
                              (method) => DropdownMenuItem(
                                value: method,
                                child: Text(method),
                              ),
                            )
                            .toList(),
                        onChanged: submitting
                            ? null
                            : (value) {
                                if (value != null) {
                                  setSheetState(() => paymentMethod = value);
                                }
                              },
                      ),
                      const SizedBox(height: 14),
                      if (selectedLabel.isNotEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: const Color(0xFFF5F7F4),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            'Selected: $selectedLabel ($paymentMethod)\n'
                            'Amount: ₱${ClaseccoSecurity.fromCents(selectedLabel == 'Custom payment' ? (ClaseccoSecurity.parseStrictCents(customController.text) ?? 0) : selectedAmountCents).toStringAsFixed(2)}\n'
                            'Security: Protected by duplicate-submission lock. Loan balance updates only after official posting.',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton(
                          onPressed: submitting
                              ? null
                              : () async {
                                  final amountCents =
                                      selectedLabel == 'Custom payment'
                                          ? ClaseccoSecurity.parseStrictCents(
                                              customController.text,
                                            )
                                          : selectedAmountCents;
                                  if (selectedLabel.isEmpty ||
                                      amountCents == null ||
                                      amountCents <= 0 ||
                                      amountCents > maxPayableCents) {
                                    ScaffoldMessenger.of(context).showSnackBar(
                                      const SnackBar(
                                        content: Text(
                                          'Select an option and enter a valid amount (up to 2 decimal places) within the permitted balance.',
                                        ),
                                      ),
                                    );
                                    return;
                                  }
                                  setSheetState(() => submitting = true);
                                  await _submitRepayment(
                                    sheetContext,
                                    loan.id,
                                    ClaseccoSecurity.fromCents(amountCents),
                                    paymentMethod,
                                    idempotencyKey,
                                  );
                                  if (sheetContext.mounted) {
                                    setSheetState(() => submitting = false);
                                  }
                                },
                          child: submitting
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text('Submit for processing'),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
      );
    } finally {
      customController.dispose();
    }
  }

  Future<void> _submitRepayment(
    BuildContext sheetContext,
    String loanId,
    double amount,
    String paymentMethod,
    String idempotencyKey,
  ) async {
    try {
      await sl<MemberRepository>().submitRepayment(
        loanId: loanId,
        amount: amount,
        paymentMethod: paymentMethod,
        idempotencyKey: idempotencyKey,
      );
      if (!mounted) return;
      if (sheetContext.mounted) {
        Navigator.pop(sheetContext);
      }
      await _loadRepayments();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Repayment submitted for verification. The balance changes only after posting.',
          ),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  Widget _buildRecordCard(MemberRepaymentRecord record) {
    final isSchedule = record.type == 'schedule';
    final date = record.date;
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => _showRecordDetailSheet(record),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      isSchedule && record.installmentNumber != null
                          ? 'Installment ${record.installmentNumber}'
                                '${record.installmentCount == null ? '' : ' of ${record.installmentCount}'}'
                          : isSchedule
                              ? 'Repayment schedule'
                              : 'Payment record',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ),
                  Text(record.status),
                ],
              ),
              const SizedBox(height: 8),
              _detail('Date', date == null ? 'Unavailable' : _formatDate(date)),
              if (record.loanId.isNotEmpty) _detail('Loan', record.loanId),
              if (isSchedule && record.originalLoanAmount != null)
                _detail(
                  'Original loan amount',
                  '₱${record.originalLoanAmount!.toStringAsFixed(2)}',
                ),
              if (isSchedule && record.loanRemainingBalance != null)
                _detail(
                  'Remaining loan balance',
                  '₱${record.loanRemainingBalance!.toStringAsFixed(2)}',
                ),
              if (isSchedule && record.totalRepaymentAmount != null)
                _detail(
                  'Total repayment',
                  '₱${record.totalRepaymentAmount!.toStringAsFixed(2)}',
                ),
              if (record.referenceNumber.isNotEmpty)
                _detail('Reference', record.referenceNumber),
              if (record.paymentMethod.isNotEmpty)
                _detail('Method', record.paymentMethod),
              _detail(
                isSchedule ? 'Installment amount' : 'Amount',
                '₱${record.amount.toStringAsFixed(2)}',
              ),
              if (isSchedule) ...[
                _detail('Paid', '₱${record.paidAmount.toStringAsFixed(2)}'),
                if (record.remainingAmount != null)
                  _detail(
                    'Remaining',
                    '₱${record.remainingAmount!.toStringAsFixed(2)}',
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  void _showRecordDetailSheet(MemberRepaymentRecord record) {
    final isSchedule = record.type == 'schedule';
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isSchedule ? 'Installment Breakdown' : 'Payment Receipt Status',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              _detail('Status', record.status),
              if (record.loanId.isNotEmpty) _detail('Loan ID', record.loanId),
              if (record.referenceNumber.isNotEmpty)
                _detail('Reference No.', record.referenceNumber),
              if (record.paymentMethod.isNotEmpty)
                _detail('Payment Method', record.paymentMethod),
              _detail(
                'Principal',
                '₱${record.principalAmount.toStringAsFixed(2)}',
              ),
              _detail(
                'Interest',
                '₱${record.interestAmount.toStringAsFixed(2)}',
              ),
              _detail('Total Amount', '₱${record.amount.toStringAsFixed(2)}'),
              if (isSchedule)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'Note: Per CLASECCO Billing Statement, regular payroll billing adds ₱100.00 Share Capital and ₱100.00 Savings deposit monthly.',
                    style: TextStyle(fontSize: 12, color: Color(0xFF4C5549)),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _detail(String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        SizedBox(
          width: 112,
          child: Text(label, style: const TextStyle(color: Color(0xFF70796D))),
        ),
        Expanded(child: Text(value)),
      ],
    ),
  );

  double? _totalRepaymentFor(String loanId) {
    final schedules = _records.where(
      (record) => record.loanId == loanId && record.type == 'schedule',
    );
    if (schedules.isEmpty) return null;
    return schedules.first.totalRepaymentAmount ??
        schedules.fold<double>(0, (total, record) => total + record.amount);
  }

  Widget _buildMessage(IconData icon, String message, {Widget? action}) => Card(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Column(
        children: [
          Icon(icon, size: 32, color: const Color(0xFF70796D)),
          const SizedBox(height: 8),
          Text(message, textAlign: TextAlign.center),
          ?action,
        ],
      ),
    ),
  );

  String _formatDate(DateTime date) =>
      '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
}
