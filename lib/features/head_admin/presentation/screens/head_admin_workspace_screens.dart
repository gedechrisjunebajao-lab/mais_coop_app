import 'package:flutter/material.dart';

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mais_coop_app/core/network/api_config.dart';

import '../../../../app/dependency_injection.dart';
import '../../domain/repositories/head_admin_repository.dart';

import '../../../loan_officer/data/loan_application_store.dart';

class HeadAdminApprovalsScreen extends StatefulWidget {
  const HeadAdminApprovalsScreen({super.key});

  @override
  State<HeadAdminApprovalsScreen> createState() =>
      _HeadAdminApprovalsScreenState();
}

class _HeadAdminApprovalsScreenState extends State<HeadAdminApprovalsScreen> {
  String _search = '';
  String _filter = 'All';

  @override
  void initState() {
    super.initState();
    loanAppStore.addListener(_refresh);
    _syncBackendApplications();
  }

  Future<void> _syncBackendApplications() async {
    try {
      final records = await sl<HeadAdminRepository>().getApplications();
      for (final record in records) {
        final id = record['loanId']?.toString() ?? '';
        if (id.isEmpty) continue;
        final existing = loanAppStore.applications.where((app) => app.id == id);
        if (existing.isNotEmpty) continue;

        final user = record['userId'];
        final member = user is Map ? Map<String, dynamic>.from(user) : null;
        final memberName = member == null
            ? 'Member'
            : [member['firstName'], member['middleName'], member['lastName']]
                  .where((part) => part != null && part.toString().isNotEmpty)
                  .join(' ');
        final memberId =
            record['memberId']?.toString() ??
            member?['memberId']?.toString() ??
            '';
        final product = record['loanProductId'];
        final productName = product is Map
            ? product['name']?.toString() ?? 'Loan'
            : 'Loan';
        final status = _mapStatus(record['status']?.toString());
        final details = record['applicationDetails'];
        final supporting = record['supportingDocuments'];
        final detailsMap = details is Map
            ? Map<String, dynamic>.from(details)
            : const {};
        final supportingMap = supporting is Map
            ? Map<String, dynamic>.from(supporting)
            : const {};

        loanAppStore.addApplication(
          LoanApplicationModel(
            id: id,
            memberId: memberId,
            memberName: memberName,
            membershipNumber: memberId,
            loanProduct: productName,
            requestedAmount: _number(record['requestedAmount']),
            assessedAmount: _number(record['approvedAmount']),
            loanPurpose:
                record['loanPurpose']?.toString() ??
                detailsMap['loanPurpose']?.toString() ??
                '',
            repaymentPeriod: '${record['loanTerm'] ?? 0} months',
            submissionDate: _date(record['applicationDate']),
            status: status,
            eligibilityChecks: const [],
            documents: supportingMap.entries
                .map(
                  (entry) => DocumentVerificationModel(
                    name: entry.key,
                    uploadDate: _date(record['applicationDate']),
                    status: entry.value.toString().isEmpty
                        ? 'Pending Verification'
                        : 'Verified',
                    remarks: entry.value.toString(),
                  ),
                )
                .toList(),
            assessment: LoanAssessmentModel(
              eligibilityAssessment: '',
              financialAssessment: '',
              reviewRemarks: record['returnReason']?.toString() ?? '',
              missingRequirements: '',
              recommendedAction: '',
            ),
            history: [
              ReviewHistoryModel(
                timestamp: _date(record['applicationDate']),
                officerName: 'System',
                action: 'Application submitted',
                remarks: 'Persisted loan application received from backend.',
              ),
            ],
            currentPipelineStep: 3,
            pipelineStages: const [
              'Loan Officer',
              'Bookkeeping',
              'Accounting',
              'Head Admin',
              'Cashier',
            ],
          ),
        );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load applications: $error')),
      );
    }
  }

  String _mapStatus(String? status) {
    if (status == null) return 'Pending Review';
    switch (status) {
      case 'Submitted':
        return 'Pending Review';
      case 'Under Evaluation':
        return 'Under Review';
      case 'Returned for Correction':
        return 'Returned';
      case 'For Final Approval':
        return 'For Final Approval';
      case 'Approved':
      case 'For Release':
        return 'Approved';
      default:
        return status;
    }
  }

  double _number(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  String _date(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    if (date == null) return 'Unknown';
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    loanAppStore.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final loans = loanAppStore.applications.where((app) {
      final matchesSearch =
          _search.isEmpty ||
          app.memberName.toLowerCase().contains(_search.toLowerCase()) ||
          app.id.toLowerCase().contains(_search.toLowerCase()) ||
          app.membershipNumber.toLowerCase().contains(_search.toLowerCase());
      final isReady = loanAppStore.isReadyForFinalApproval(app);
      if (_filter == 'Awaiting Final Approval') return isReady && matchesSearch;
      if (_filter == 'Approved') {
        return (app.status == 'Approved' ||
                app.status == 'Ready for Release') &&
            matchesSearch;
      }
      return (isReady ||
              app.status == 'Approved' ||
              app.status == 'Ready for Release') &&
          matchesSearch;
    }).toList();

    return RefreshIndicator(
      onRefresh: () async {
        _refresh();
        await Future<void>.delayed(const Duration(milliseconds: 250));
      },
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Loan Approvals',
            style: TextStyle(
              fontFamily: 'Outfit',
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            onChanged: (value) => setState(() => _search = value),
            decoration: const InputDecoration(
              hintText: 'Search member or application',
              prefixIcon: Icon(Icons.search),
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            children: ['All', 'Awaiting Final Approval', 'Approved']
                .map(
                  (filter) => ChoiceChip(
                    label: Text(filter),
                    selected: _filter == filter,
                    onSelected: (_) => setState(() => _filter = filter),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 12),
          if (loans.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 48),
              child: Center(
                child: Text('No applications are available for final review.'),
              ),
            )
          else
            for (final app in loans) _buildLoanCard(context, app),
        ],
      ),
    );
  }

  Widget _buildLoanCard(BuildContext context, LoanApplicationModel app) {
    final isReady = loanAppStore.isReadyForFinalApproval(app);
    final amount = app.assessedAmount ?? app.requestedAmount;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => HeadAdminApplicationReviewScreen(appId: app.id),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      app.memberName,
                      style: const TextStyle(
                        fontFamily: 'Outfit',
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  _StatusBadge(app.status),
                ],
              ),
              const SizedBox(height: 8),
              Text('${app.id}  |  ${app.membershipNumber}'),
              Text(app.loanProduct),
              const SizedBox(height: 8),
              Text(
                'Requested ₱${app.requestedAmount.toStringAsFixed(2)}',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              Text('Verified/assessed ₱${amount.toStringAsFixed(2)}'),
              Text('Submitted ${app.submissionDate}'),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          HeadAdminApplicationReviewScreen(appId: app.id),
                    ),
                  ),
                  child: Text(isReady ? 'Review Application' : 'View Details'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class HeadAdminApplicationReviewScreen extends StatefulWidget {
  final String appId;

  const HeadAdminApplicationReviewScreen({super.key, required this.appId});

  @override
  State<HeadAdminApplicationReviewScreen> createState() =>
      _HeadAdminApplicationReviewScreenState();
}

class _HeadAdminApplicationReviewScreenState
    extends State<HeadAdminApplicationReviewScreen> {
  final _amountController = TextEditingController();
  final _remarksController = TextEditingController();

  LoanApplicationModel get app => loanAppStore.applications.firstWhere(
    (item) => item.id == widget.appId,
    orElse: () => loanAppStore.applications.first,
  );

  @override
  void initState() {
    super.initState();
    loanAppStore.addListener(_refresh);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_amountController.text.isEmpty) {
      _amountController.text = (app.assessedAmount ?? app.requestedAmount)
          .toStringAsFixed(0);
    }
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    loanAppStore.removeListener(_refresh);
    _amountController.dispose();
    _remarksController.dispose();
    super.dispose();
  }

  bool get _completedLoanReview => app.history.any(
    (entry) =>
        entry.action.toLowerCase().contains('eligible') ||
        entry.action.toLowerCase().contains('recommend'),
  );

  bool get _completedAccounting => app.history.any(
    (entry) =>
        entry.action.toLowerCase().contains('account') ||
        entry.action.toLowerCase().contains('verify payment'),
  );

  bool get _completedPreAudit => app.history.any(
    (entry) =>
        entry.action.toLowerCase().contains('pre-audit') ||
        entry.action.toLowerCase().contains('forward to head admin'),
  );

  void _showDecision({
    required String title,
    required String confirmLabel,
    required bool isApproval,
  }) {
    _remarksController.clear();
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (isApproval) ...[
                const Text('Final approved amount'),
                const SizedBox(height: 8),
                TextField(
                  controller: _amountController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(prefixText: 'PHP '),
                ),
                const SizedBox(height: 12),
              ],
              const Text('Reason or remarks'),
              const SizedBox(height: 8),
              TextField(
                controller: _remarksController,
                maxLines: 4,
                decoration: const InputDecoration(
                  hintText: 'Enter documented remarks',
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final reason = _remarksController.text.trim();
              bool saved = false;
              if (isApproval) {
                final amount = double.tryParse(_amountController.text);
                if (amount == null || amount <= 0) {
                  Navigator.pop(dialogContext);
                  _snack('Enter a valid approved amount.');
                  return;
                }
                if (reason.isEmpty ||
                    !loanAppStore.isReadyForFinalApproval(app)) {
                  Navigator.pop(dialogContext);
                  _snack(
                    'Complete the required review stages and enter remarks before approval.',
                  );
                  return;
                }
                try {
                  await sl<HeadAdminRepository>().updateApplicationStatus(
                    loanId: app.id,
                    status: 'Approved',
                    remarks: reason,
                    approvedAmount: amount,
                  );
                } catch (error) {
                  if (!mounted) return;
                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext);
                  }
                  _snack('Could not save final approval: $error');
                  return;
                }
                if (!mounted) return;
                saved = loanAppStore.approveApplication(
                  appId: app.id,
                  approvedAmount: amount,
                  remarks: reason,
                );
              } else if (title == 'Return for Correction') {
                saved = loanAppStore.returnApplication(
                  appId: app.id,
                  reason: reason,
                  responsibleStage: 'Loan Officer',
                );
              } else {
                saved = loanAppStore.declineApplication(
                  appId: app.id,
                  reason: reason,
                );
              }
              if (!mounted) return;
              if (dialogContext.mounted) {
                Navigator.pop(dialogContext);
              }
              _snack(
                saved ? '$confirmLabel saved successfully.' : 'Decision could not be saved. Complete required stages and enter valid remarks.',
              );
              if (saved) setState(() {});
            },
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final ready = loanAppStore.isReadyForFinalApproval(app);
    final canApprove =
        ready &&
        app.status != 'Approved' &&
        app.status != 'Released' &&
        app.status != 'Declined';

    return Scaffold(
      appBar: AppBar(title: Text('Application ${app.id}')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    app.memberName,
                    style: const TextStyle(
                      fontFamily: 'Outfit',
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Text('Member ID: ${app.memberId}'),
                  Text('Membership: ${app.membershipNumber}'),
                  const SizedBox(height: 12),
                  Text('Application number: ${app.id}'),
                  Text('Loan type: ${app.loanProduct}'),
                  Text(
                    'Requested amount: ₱${app.requestedAmount.toStringAsFixed(2)}',
                  ),
                  Text(
                    'Verified amount: ₱${(app.assessedAmount ?? app.requestedAmount).toStringAsFixed(2)}',
                  ),
                  Text('Purpose: ${app.loanPurpose}'),
                  Text('Term: ${app.repaymentPeriod}'),
                  Text('Submitted: ${app.submissionDate}'),
                  const SizedBox(height: 8),
                  _StatusBadge(app.status),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          _ReviewSection(
            title: 'Loan Officer Review',
            complete: _completedLoanReview,
            employee: 'Jordan Lee',
            findings: app.assessment.eligibilityAssessment,
            remarks: app.assessment.reviewRemarks,
          ),
          _ReviewSection(
            title: 'Account Officer Verification',
            complete: _completedAccounting,
            employee: 'Casey Rivera',
            findings: app.assessment.financialAssessment,
            remarks: app.assessment.reviewRemarks,
          ),
          _ReviewSection(
            title: 'Bookkeeping Officer Pre-Audit',
            complete: _completedPreAudit,
            employee: 'Morgan Patel',
            findings: app.assessment.financialAssessment,
            remarks: app.assessment.missingRequirements,
          ),
          const SizedBox(height: 12),
          const Text(
            'Application Progress',
            style: TextStyle(
              fontFamily: 'Outfit',
              fontSize: 17,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < app.pipelineStages.length; i++)
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                i < app.currentPipelineStep
                    ? Icons.check_circle
                    : i == app.currentPipelineStep
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                color: i <= app.currentPipelineStep
                    ? const Color(0xFF2A7C13)
                    : const Color(0xFF70796D),
              ),
              title: Text(app.pipelineStages[i]),
              subtitle: Text(
                i < app.currentPipelineStep
                    ? 'Completed'
                    : i == app.currentPipelineStep
                    ? 'Current stage'
                    : 'Pending',
              ),
            ),
          const SizedBox(height: 16),
          if (!canApprove)
            Text(
              ready
                  ? 'This application is already in a final or completed status.'
                  : 'Final approval is unavailable until all required review stages are complete.',
            ),
          if (canApprove) ...[
            FilledButton(
              onPressed: () => _showDecision(
                title: 'Approve Loan',
                confirmLabel: 'Confirm Approval',
                isApproval: true,
              ),
              child: const Text('Approve'),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () => _showDecision(
                title: 'Return for Correction',
                confirmLabel: 'Submit Return',
                isApproval: false,
              ),
              child: const Text('Return for Correction'),
            ),
            const SizedBox(height: 8),
          ],
          if (app.status != 'Approved' &&
              app.status != 'Released' &&
              app.status != 'Declined')
            OutlinedButton(
              onPressed: () => _showDecision(
                title: 'Decline Application',
                confirmLabel: 'Confirm Decline',
                isApproval: false,
              ),
              child: const Text('Decline'),
            ),
        ],
      ),
    );
  }
}

class _ReviewSection extends StatelessWidget {
  final String title;
  final bool complete;
  final String employee;
  final String findings;
  final String remarks;

  const _ReviewSection({
    required this.title,
    required this.complete,
    required this.employee,
    required this.findings,
    required this.remarks,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    title,
                    style: const TextStyle(
                      fontFamily: 'Outfit',
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
                Text(complete ? 'Completed' : 'Pending'),
              ],
            ),
            const SizedBox(height: 8),
            Text('Reviewing employee: $employee'),
            Text('Findings: $findings'),
            Text('Remarks: $remarks'),
          ],
        ),
      ),
    );
  }
}

class HeadAdminEmployeesScreen extends StatefulWidget {
  const HeadAdminEmployeesScreen({super.key});

  @override
  State<HeadAdminEmployeesScreen> createState() =>
      _HeadAdminEmployeesScreenState();
}

class _HeadAdminEmployeesScreenState extends State<HeadAdminEmployeesScreen> {
  List<Map<String, dynamic>> _employees = const [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final preferences = await SharedPreferences.getInstance();
      final token = preferences.getString('auth_access_token');
      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}/api/cooperative/employees'),
        headers: {'Authorization': 'Bearer ${token ?? ''}'},
      );
      if (response.statusCode != 200) {
        throw Exception('Could not load employees.');
      }
      final body = jsonDecode(response.body) as List<dynamic>;
      if (!mounted) return;
      setState(() {
        _employees = body
            .map((item) => Map<String, dynamic>.from(item as Map))
            .toList();
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = 'Employees could not be loaded.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Employee Management',
            style: TextStyle(
              fontFamily: 'Outfit',
              fontSize: 22,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 12),
          if (_loading)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              ),
            )
          else if (_error != null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(_error!),
              ),
            )
          else if (_employees.isEmpty)
            const Card(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Text('No employee accounts are available.'),
              ),
            )
          else
            for (final employee in _employees)
              Card(
                child: ListTile(
                  leading: const CircleAvatar(
                    child: Icon(Icons.badge_outlined),
                  ),
                  title: Text(
                    '${employee['firstName'] ?? ''} ${employee['lastName'] ?? ''}'
                        .trim(),
                  ),
                  subtitle: Text(
                    '${employee['userId'] ?? ''} | ${employee['role'] ?? ''}\n'
                    '${employee['accountStatus'] ?? 'Active'}',
                  ),
                  isThreeLine: true,
                  trailing: const Icon(Icons.chevron_right),
                ),
              ),
        ],
      ),
    );
  }
}

class HeadAdminLoansScreen extends StatelessWidget {
  const HeadAdminLoansScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'System Loans',
          style: TextStyle(
            fontFamily: 'Outfit',
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        for (final app in loanAppStore.applications)
          Card(
            child: ListTile(
              title: Text(app.memberName),
              subtitle: Text(
                '${app.id} | ${app.loanProduct}\nStatus: ${app.status}',
              ),
              isThreeLine: true,
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) =>
                      HeadAdminApplicationReviewScreen(appId: app.id),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class HeadAdminMembersScreen extends StatelessWidget {
  const HeadAdminMembersScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final members = <String, LoanApplicationModel>{};
    for (final app in loanAppStore.applications) {
      members.putIfAbsent(app.memberId, () => app);
    }
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Member Management',
          style: TextStyle(
            fontFamily: 'Outfit',
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        for (final app in members.values)
          Card(
            child: ListTile(
              leading: const CircleAvatar(child: Icon(Icons.person)),
              title: Text(app.memberName),
              subtitle: Text(
                '${app.memberId} | ${app.membershipNumber}\nActive member',
              ),
              isThreeLine: true,
              trailing: const Icon(Icons.chevron_right),
            ),
          ),
      ],
    );
  }
}

class HeadAdminTransactionsScreen extends StatelessWidget {
  const HeadAdminTransactionsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Transactions',
          style: TextStyle(
            fontFamily: 'Outfit',
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        if (loanAppStore.transactions.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('No completed release transactions yet.'),
            ),
          )
        else
          for (final transaction in loanAppStore.transactions)
            Card(
              child: ListTile(
                leading: const Icon(Icons.receipt_long),
                title: Text(transaction.memberName),
                subtitle: Text(
                  '${transaction.transactionId}\n'
                  '₱${transaction.amount.toStringAsFixed(2)} | ${transaction.status}\n'
                  '${transaction.cashierName} | ${transaction.releaseDate}',
                ),
                isThreeLine: true,
              ),
            ),
      ],
    );
  }
}

class HeadAdminReportsScreen extends StatelessWidget {
  const HeadAdminReportsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final apps = loanAppStore.applications;
    final approved = apps
        .where(
          (app) =>
              app.status == 'Approved' || app.status == 'Ready for Release',
        )
        .length;
    final released = apps.where((app) => app.status == 'Released').length;
    final declined = apps.where((app) => app.status == 'Declined').length;
    final approvedAmount = apps
        .where(
          (app) =>
              app.status == 'Approved' ||
              app.status == 'Ready for Release' ||
              app.status == 'Released',
        )
        .fold<double>(
          0,
          (sum, app) => sum + (app.assessedAmount ?? app.requestedAmount),
        );
    final releasedAmount = loanAppStore.transactions.fold<double>(
      0,
      (sum, transaction) => sum + transaction.amount,
    );

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Reports & Analytics',
          style: TextStyle(
            fontFamily: 'Outfit',
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _ReportMetric('Applications', '${apps.length}'),
            _ReportMetric('Approved', '$approved'),
            _ReportMetric('Released', '$released'),
            _ReportMetric('Declined', '$declined'),
            _ReportMetric(
              'Approved Amount',
              '₱${approvedAmount.toStringAsFixed(2)}',
            ),
            _ReportMetric(
              'Released Amount',
              '₱${releasedAmount.toStringAsFixed(2)}',
            ),
          ],
        ),
      ],
    );
  }
}

class _ReportMetric extends StatelessWidget {
  final String label;
  final String value;

  const _ReportMetric(this.label, this.value);

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 164,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(value, style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 4),
              Text(label),
            ],
          ),
        ),
      ),
    );
  }
}

class HeadAdminNotificationsScreen extends StatefulWidget {
  const HeadAdminNotificationsScreen({super.key});

  @override
  State<HeadAdminNotificationsScreen> createState() =>
      _HeadAdminNotificationsScreenState();
}

class _HeadAdminNotificationsScreenState
    extends State<HeadAdminNotificationsScreen> {
  @override
  void initState() {
    super.initState();
    loanAppStore.addListener(_refresh);
  }

  @override
  void dispose() {
    loanAppStore.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final notifications = loanAppStore.getNotificationsFor('head-admin');
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Notifications',
          style: TextStyle(
            fontFamily: 'Outfit',
            fontSize: 22,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        if (notifications.isEmpty)
          const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text('No Head Admin notifications.'),
            ),
          )
        else
          for (final notification in notifications)
            Card(
              child: ListTile(
                title: Text(notification.title),
                subtitle: Text(
                  '${notification.message}\n${notification.timestamp}',
                ),
                isThreeLine: true,
              ),
            ),
      ],
    );
  }
}

class _StatusBadge extends StatelessWidget {
  final String status;

  const _StatusBadge(this.status);

  @override
  Widget build(BuildContext context) {
    final lower = status.toLowerCase();
    final color =
        lower == 'approved' ||
            lower == 'ready for release' ||
            lower == 'released'
        ? const Color(0xFF2A7C13)
        : lower == 'declined'
        ? const Color(0xFFC62828)
        : const Color(0xFF4C5549);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color),
      ),
      child: Text(
        status,
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
