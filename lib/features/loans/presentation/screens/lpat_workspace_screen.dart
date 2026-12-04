import 'package:flutter/material.dart';

import '../../../../app/dependency_injection.dart';
import '../../../../core/authorization/access_control.dart';
import '../../../../core/formatting/display_format.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/permissions_service.dart';
import '../../../auth/domain/entities/user_entity.dart';
import '../../../auth/domain/repositories/auth_repository.dart';
import '../../data/lpat_repository.dart';

class LpatWorkspaceScreen extends StatefulWidget {
  const LpatWorkspaceScreen({
    super.key,
    this.repository,
    this.roleOverride,
  });

  final LpatRepository? repository;
  final UserRole? roleOverride;

  @override
  State<LpatWorkspaceScreen> createState() => _LpatWorkspaceScreenState();
}

class _LpatWorkspaceScreenState extends State<LpatWorkspaceScreen> {
  late final LpatRepository _repo;
  final _searchController = TextEditingController();
  final _startDateController = TextEditingController();
  final _endDateController = TextEditingController();

  AccessControl? _access;
  bool _accessDenied = false;
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _payload;

  String _statusFilter = '';
  String _productFilter = '';
  int _page = 1;

  static const _statusOptions = [
    '',
    'Active',
    'Overdue',
    'Approved',
    'For Release',
    'Paid',
    'Submitted',
    'Under Evaluation',
  ];

  @override
  void initState() {
    super.initState();
    _repo = widget.repository ?? sl<LpatRepository>();
    _bootstrap();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _startDateController.dispose();
    _endDateController.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    if (widget.roleOverride != null) {
      _access = AccessControl.forRole(widget.roleOverride);
    } else {
      final role = await getIt<AuthRepository>().getCurrentRole();
      if (role == null) {
        if (!mounted) return;
        setState(() {
          _accessDenied = true;
          _loading = false;
        });
        return;
      }
      final res = await getIt<PermissionsService>().resolveAccess(role);
      _access = res.access;
    }

    if (!(_access?.canView('06') ?? false)) {
      if (!mounted) return;
      setState(() {
        _accessDenied = true;
        _loading = false;
      });
      return;
    }

    await _load();
  }

  Future<void> _load({int? page}) async {
    final targetPage = page ?? _page;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await _repo.getPortfolio(
        status: _statusFilter,
        productId: _productFilter,
        startDate: _startDateController.text.trim(),
        endDate: _endDateController.text.trim(),
        search: _searchController.text.trim(),
        page: targetPage,
        limit: 20,
      );
      if (!mounted) return;
      setState(() {
        _page = targetPage;
        _payload = data;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load portfolio analysis: $e';
        _loading = false;
      });
    }
  }

  double _num(dynamic v) => v is num ? v.toDouble() : (double.tryParse('${v ?? ''}') ?? 0);
  int _int(dynamic v) => v is int ? v : (int.tryParse('${v ?? ''}') ?? 0);

  void _showLoanDetail(Map<String, dynamic> loan) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${loan['loanId'] ?? '-'} · ${loan['memberName'] ?? 'Member'}',
              style: const TextStyle(fontFamily: 'Outfit', fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            _detailRow('Member ID', '${loan['memberId'] ?? '-'}'),
            _detailRow('Product', '${loan['productName'] ?? '-'}'),
            _detailRow('Status', '${loan['status'] ?? '-'}'),
            _detailRow('Term', '${loan['loanTerm'] ?? 0} months'),
            _detailRow('Requested', formatMoney(_num(loan['requestedAmount']))),
            _detailRow('Approved', formatMoney(_num(loan['approvedAmount']))),
            _detailRow('Released', formatMoney(_num(loan['releasedAmount']))),
            _detailRow('Remaining Balance', formatMoney(_num(loan['remainingBalance']))),
            _detailRow('Application Date', '${loan['applicationDate'] ?? '-'}'.split('T').first),
            if (loan['releaseDate'] != null)
              _detailRow('Release Date', '${loan['releaseDate']}'.split('T').first),
            if (loan['nextDueDate'] != null)
              _detailRow('Next Due Date', '${loan['nextDueDate']}'.split('T').first),
            const SizedBox(height: 12),
          ],
        ),
      ),
    );
  }

  Widget _detailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: Color(0xFF4C5549))),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_accessDenied) {
      return Scaffold(
        appBar: AppBar(title: const Text('06 LPAT Center')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text('You do not have permission to view Loan Portfolio Analysis (06).'),
          ),
        ),
      );
    }

    final portfolio = (_payload?['portfolioSummary'] as Map?) ?? const {};
    final approvedVsReleased = (portfolio['approvedVsReleased'] as Map?) ?? const {};
    final par = (portfolio['par'] as Map?) ?? const {};
    final collection = (portfolio['collectionPerformance'] as Map?) ?? const {};
    final filtered = (_payload?['filteredSummary'] as Map?) ?? const {};
    final byStatus = ((filtered['byStatus'] as List?) ?? const []).whereType<Map>().toList();
    final byProduct = ((filtered['byProduct'] as List?) ?? const []).whereType<Map>().toList();
    final loans = ((_payload?['loans'] as List?) ?? const []).whereType<Map>().toList();
    final pagination = (_payload?['pagination'] as Map?) ?? const {};

    final collectionRate = collection['collectionRatePercent'];
    final collectionDisplay = collectionRate == null ? 'N/A (No due schedule)' : '${_num(collectionRate).toStringAsFixed(2)}%';

    return Scaffold(
      appBar: AppBar(
        title: const Text('06 LPAT Center — Portfolio Analysis'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: () => _load(page: 1),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        ElevatedButton(onPressed: () => _load(), child: const Text('Retry')),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: () => _load(page: 1),
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      const Text(
                        'Portfolio-Wide Exposure (Unfiltered)',
                        style: TextStyle(fontFamily: 'Outfit', fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      if (_payload?['asOf'] != null)
                        Text(
                          'As of: ${_payload!['asOf'].toString().split('.').first} UTC',
                          style: const TextStyle(fontSize: 12, color: Color(0xFF4C5549)),
                        ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          _KpiCard(
                            label: 'Active / Overdue Loans',
                            value: '${_int(portfolio['activeLoanCount'])}',
                          ),
                          _KpiCard(
                            label: 'Total Outstanding',
                            value: formatMoney(_num(portfolio['totalOutstandingBalance'])),
                          ),
                          _KpiCard(
                            label: 'Released Principal',
                            value: formatMoney(_num(portfolio['totalReleasedPrincipal'])),
                          ),
                          _KpiCard(
                            label: 'PAR (1+ Days)',
                            value: '${formatMoney(_num(par['parBalance']))} (${_num(par['parRatioPercent']).toStringAsFixed(2)}%)',
                            subtitle: 'Overdue loans: ${_int(par['overdueLoanCount'])} · Arrears: ${formatMoney(_num(par['overdueInstallmentAmount']))}',
                          ),
                          _KpiCard(
                            label: 'Collection Rate',
                            value: collectionDisplay,
                            subtitle: 'Paid ${formatMoney(_num(collection['totalPaidAmount']))} / Due ${formatMoney(_num(collection['totalScheduledAmount']))}',
                          ),
                          _KpiCard(
                            label: 'Approved vs Released',
                            value: '${_int(approvedVsReleased['releasedCount'])} / ${_int(approvedVsReleased['approvedCount'])} loans',
                            subtitle: 'Pending release: ${_int(approvedVsReleased['pendingReleaseCount'])} (${formatMoney(_num(approvedVsReleased['pendingReleaseAmount']))})',
                          ),
                        ],
                      ),
                      const SizedBox(height: 20),
                      const Text(
                        'Filtered Breakdown & Loan Drill-Down',
                        style: TextStyle(fontFamily: 'Outfit', fontSize: 18, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _searchController,
                              decoration: const InputDecoration(
                                hintText: 'Search loan ID, member ID, or name...',
                                prefixIcon: Icon(Icons.search),
                              ),
                              onSubmitted: (_) => _load(page: 1),
                            ),
                          ),
                          const SizedBox(width: 8),
                          ElevatedButton(
                            onPressed: () => _load(page: 1),
                            child: const Text('Apply'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Expanded(
                            child: TextField(
                              controller: _startDateController,
                              decoration: const InputDecoration(labelText: 'Start Date (YYYY-MM-DD)'),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: _endDateController,
                              decoration: const InputDecoration(labelText: 'End Date (YYYY-MM-DD)'),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Row(
                          children: _statusOptions
                              .map(
                                (s) => Padding(
                                  padding: const EdgeInsets.only(right: 8),
                                  child: ChoiceChip(
                                    label: Text(s.isEmpty ? 'All Statuses' : s),
                                    selected: _statusFilter == s,
                                    onSelected: (_) {
                                      setState(() => _statusFilter = s);
                                      _load(page: 1);
                                    },
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ),
                      if (byProduct.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        DropdownButtonFormField<String>(
                          initialValue: byProduct.any((p) => '${p['productId']}' == _productFilter)
                              ? _productFilter
                              : '',
                          items: [
                            const DropdownMenuItem(value: '', child: Text('All Products')),
                            ...byProduct.map(
                              (p) => DropdownMenuItem(
                                value: '${p['productId']}',
                                child: Text('${p['productName']} (${p['count']})'),
                              ),
                            ),
                          ],
                          onChanged: (v) {
                            setState(() => _productFilter = v ?? '');
                            _load(page: 1);
                          },
                          decoration: const InputDecoration(labelText: 'Filter by Product'),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Card(
                        color: const Color(0xFFEFF8E9),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Filtered Scope: ${_int(filtered['loanCount'])} loans · Outstanding ${formatMoney(_num(filtered['totalOutstandingBalance']))}',
                                style: const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              if (byStatus.isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Wrap(
                                  spacing: 8,
                                  runSpacing: 4,
                                  children: byStatus
                                      .map((s) => Chip(label: Text('${s['status']}: ${s['count']}')))
                                      .toList(),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      if (loans.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 32),
                          child: Center(child: Text('No loans match the selected filters.')),
                        )
                      else
                        ...loans.map(
                          (loan) => Card(
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              title: Text('${loan['loanId']} · ${loan['memberName']}'),
                              subtitle: Text(
                                '${loan['productName']} · Outstanding: ${formatMoney(_num(loan['remainingBalance']))}',
                              ),
                              trailing: Chip(label: Text('${loan['status']}')),
                              onTap: () => _showLoanDetail(Map<String, dynamic>.from(loan)),
                            ),
                          ),
                        ),
                      const SizedBox(height: 8),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          TextButton(
                            onPressed: _page > 1 ? () => _load(page: _page - 1) : null,
                            child: const Text('Previous'),
                          ),
                          Text('Page $_page of ${_int(pagination['totalPages'])}'),
                          TextButton(
                            onPressed: pagination['hasMore'] == true ? () => _load(page: _page + 1) : null,
                            child: const Text('Next'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({required this.label, required this.value, this.subtitle});

  final String label;
  final String value;
  final String? subtitle;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 260,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontSize: 12, color: Color(0xFF4C5549))),
              const SizedBox(height: 4),
              Text(
                value,
                style: const TextStyle(
                  fontFamily: 'Outfit',
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF2A7C13),
                ),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 4),
                Text(subtitle!, style: const TextStyle(fontSize: 11, color: Color(0xFF4C5549))),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
