import 'package:flutter/material.dart';

import '../../../../app/dependency_injection.dart';
import '../../../../core/authorization/access_control.dart';
import '../../../../core/formatting/display_format.dart';
import '../../../../core/navigation/module_definition.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/permissions_service.dart';
import '../../../auth/domain/repositories/auth_repository.dart';
import '../../data/gltx_repository.dart';
import 'gltx_journal_detail_screen.dart';
import 'gltx_journal_form_screen.dart';

class GltxWorkspaceScreen extends StatefulWidget {
  const GltxWorkspaceScreen({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  State<GltxWorkspaceScreen> createState() => _GltxWorkspaceScreenState();
}

class _GltxWorkspaceScreenState extends State<GltxWorkspaceScreen> {
  final GltxRepository _repo = sl<GltxRepository>();
  AccessControl _access = AccessControl.forRole(null);
  bool _bootstrapping = true;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  Future<void> _bootstrap() async {
    final role = await getIt<AuthRepository>().getCurrentRole();
    if (role != null) {
      final res = await getIt<PermissionsService>().resolveAccess(role);
      _access = res.access;
    }
    if (mounted) setState(() => _bootstrapping = false);
  }

  @override
  Widget build(BuildContext context) {
    if (_bootstrapping) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return DefaultTabController(
      length: 5,
      initialIndex: widget.initialTab.clamp(0, 4),
      child: Scaffold(
        appBar: AppBar(
          title: const Text('05 GLTX — General Ledger Explorer'),
          bottom: const TabBar(
            isScrollable: true,
            labelColor: Color(0xFF2A7C13),
            unselectedLabelColor: Color(0xFF4C5549),
            indicatorColor: Color(0xFF2A7C13),
            tabs: [
              Tab(text: 'Journals'),
              Tab(text: 'Accounts'),
              Tab(text: 'Ledger'),
              Tab(text: 'Trial Balance'),
              Tab(text: 'Periods'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _JournalsTab(repo: _repo, access: _access),
            _AccountsTab(repo: _repo, access: _access),
            _LedgerTab(repo: _repo),
            _TrialBalanceTab(repo: _repo),
            _PeriodsTab(repo: _repo, access: _access),
          ],
        ),
      ),
    );
  }
}

class _JournalsTab extends StatefulWidget {
  const _JournalsTab({required this.repo, required this.access});
  final GltxRepository repo;
  final AccessControl access;

  @override
  State<_JournalsTab> createState() => _JournalsTabState();
}

class _JournalsTabState extends State<_JournalsTab> {
  bool _loading = true;
  String? _error;
  String _status = 'All';
  String _search = '';
  List<Map<String, dynamic>> _journals = const [];

  static const _statuses = [
    'All',
    'Draft',
    'For Verification',
    'Verified',
    'For Approval',
    'Approved',
    'Posted',
  ];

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
      final list = await widget.repo.getJournals(
        status: _status == 'All' ? null : _status,
      );
      if (!mounted) return;
      setState(() {
        _journals = list;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  double _num(dynamic v) => v is num ? v.toDouble() : (double.tryParse('${v ?? ''}') ?? 0);

  @override
  Widget build(BuildContext context) {
    final canCreate = widget.access.can('05', ModuleAction.create);
    final filtered = _journals.where((j) {
      final q = _search.trim().toLowerCase();
      if (q.isEmpty) return true;
      return (j['journalNumber'] ?? '').toString().toLowerCase().contains(q) ||
          (j['description'] ?? '').toString().toLowerCase().contains(q) ||
          (j['accountingPeriod'] ?? '').toString().toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        onChanged: (v) => setState(() => _search = v),
                        decoration: const InputDecoration(
                          hintText: 'Search journal #, description, or period...',
                          prefixIcon: Icon(Icons.search),
                        ),
                      ),
                    ),
                    IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
                  ],
                ),
                const SizedBox(height: 8),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: _statuses
                        .map(
                          (s) => Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: ChoiceChip(
                              label: Text(s),
                              selected: _status == s,
                              onSelected: (_) {
                                setState(() => _status = s);
                                _load();
                              },
                            ),
                          ),
                        )
                        .toList(),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_error!, textAlign: TextAlign.center),
                            const SizedBox(height: 12),
                            ElevatedButton(onPressed: _load, child: const Text('Retry')),
                          ],
                        ),
                      )
                    : filtered.isEmpty
                        ? const Center(child: Text('No journal entries found.'))
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: ListView.builder(
                              padding: const EdgeInsets.symmetric(horizontal: 12),
                              itemCount: filtered.length,
                              itemBuilder: (context, index) {
                                final j = filtered[index];
                                final number = (j['journalNumber'] ?? j['id']).toString();
                                return Card(
                                  child: ListTile(
                                    title: Text('$number · ${j['accountingPeriod'] ?? ''}'),
                                    subtitle: Text(
                                      '${j['description'] ?? ''}\nDR ${formatMoney(_num(j['totalDebit']))} / CR ${formatMoney(_num(j['totalCredit']))}',
                                    ),
                                    isThreeLine: true,
                                    trailing: Chip(label: Text((j['status'] ?? '').toString())),
                                    onTap: () async {
                                      await Navigator.push(
                                        context,
                                        MaterialPageRoute(
                                          builder: (_) => GltxJournalDetailScreen(
                                            journalId: number,
                                            access: widget.access,
                                          ),
                                        ),
                                      );
                                      _load();
                                    },
                                  ),
                                );
                              },
                            ),
                          ),
          ),
        ],
      ),
      floatingActionButton: canCreate
          ? FloatingActionButton.extended(
              onPressed: () async {
                final created = await Navigator.push<bool>(
                  context,
                  MaterialPageRoute(builder: (_) => const GltxJournalFormScreen()),
                );
                if (created == true) _load();
              },
              icon: const Icon(Icons.add),
              label: const Text('New Journal'),
            )
          : null,
    );
  }
}

class _AccountsTab extends StatefulWidget {
  const _AccountsTab({required this.repo, required this.access});
  final GltxRepository repo;
  final AccessControl access;

  @override
  State<_AccountsTab> createState() => _AccountsTabState();
}

class _AccountsTabState extends State<_AccountsTab> {
  bool _loading = true;
  String? _error;
  String _search = '';
  List<Map<String, dynamic>> _accounts = const [];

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
      final list = await widget.repo.getAccounts();
      if (!mounted) return;
      setState(() {
        _accounts = list;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  Future<void> _showCreateAccountDialog() async {
    final codeController = TextEditingController();
    final nameController = TextEditingController();
    final descController = TextEditingController();
    String accountType = 'Asset';
    String normalBalance = 'Debit';

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Create Chart of Account'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: codeController,
                  decoration: const InputDecoration(labelText: 'Account Code (e.g. 1010)'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: nameController,
                  decoration: const InputDecoration(labelText: 'Account Name'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: accountType,
                  items: const ['Asset', 'Liability', 'Equity', 'Income', 'Expense']
                      .map((t) => DropdownMenuItem(value: t, child: Text(t)))
                      .toList(),
                  onChanged: (v) {
                    setDialogState(() {
                      accountType = v ?? accountType;
                      normalBalance = (accountType == 'Asset' || accountType == 'Expense')
                          ? 'Debit'
                          : 'Credit';
                    });
                  },
                  decoration: const InputDecoration(labelText: 'Account Type'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: normalBalance,
                  items: const ['Debit', 'Credit']
                      .map((b) => DropdownMenuItem(value: b, child: Text(b)))
                      .toList(),
                  onChanged: (v) => setDialogState(() => normalBalance = v ?? normalBalance),
                  decoration: const InputDecoration(labelText: 'Normal Balance'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: descController,
                  decoration: const InputDecoration(labelText: 'Description (optional)'),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                try {
                  await widget.repo.createAccount(
                    accountCode: codeController.text,
                    accountName: nameController.text,
                    accountType: accountType,
                    normalBalance: normalBalance,
                    description: descController.text,
                  );
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } on ApiException catch (e) {
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      SnackBar(content: Text(e.message), backgroundColor: const Color(0xFFA52B2B)),
                    );
                  }
                }
              },
              child: const Text('Create'),
            ),
          ],
        ),
      ),
    );
    if (created == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final canAdmin = widget.access.can('05', ModuleAction.administer);
    final filtered = _accounts.where((a) {
      final q = _search.trim().toLowerCase();
      if (q.isEmpty) return true;
      return (a['accountCode'] ?? '').toString().toLowerCase().contains(q) ||
          (a['accountName'] ?? '').toString().toLowerCase().contains(q);
    }).toList();

    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    onChanged: (v) => setState(() => _search = v),
                    decoration: const InputDecoration(
                      hintText: 'Search account code or name...',
                      prefixIcon: Icon(Icons.search),
                    ),
                  ),
                ),
                IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
              ],
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(child: Text(_error!))
                    : filtered.isEmpty
                        ? const Center(child: Text('No Chart of Accounts records found.'))
                        : ListView.builder(
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            itemCount: filtered.length,
                            itemBuilder: (context, index) {
                              final a = filtered[index];
                              final active = a['isActive'] != false;
                              final code = (a['accountCode'] ?? '').toString();
                              return Card(
                                child: ListTile(
                                  title: Text('$code · ${a['accountName'] ?? ''}'),
                                  subtitle: Text('${a['accountType']} · Normal: ${a['normalBalance']}'),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Chip(label: Text(active ? 'Active' : 'Inactive')),
                                      if (canAdmin)
                                        IconButton(
                                          tooltip: active ? 'Deactivate' : 'Activate',
                                          icon: Icon(active ? Icons.visibility_off_outlined : Icons.visibility_outlined),
                                          onPressed: () async {
                                            try {
                                              await widget.repo.updateAccount(code, isActive: !active);
                                              _load();
                                            } on ApiException catch (e) {
                                              if (context.mounted) {
                                                ScaffoldMessenger.of(context).showSnackBar(
                                                  SnackBar(content: Text(e.message)),
                                                );
                                              }
                                            }
                                          },
                                        ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
          ),
        ],
      ),
      floatingActionButton: canAdmin
          ? FloatingActionButton.extended(
              onPressed: _showCreateAccountDialog,
              icon: const Icon(Icons.add),
              label: const Text('New Account'),
            )
          : null,
    );
  }
}

class _LedgerTab extends StatefulWidget {
  const _LedgerTab({required this.repo});
  final GltxRepository repo;

  @override
  State<_LedgerTab> createState() => _LedgerTabState();
}

class _LedgerTabState extends State<_LedgerTab> {
  final _periodController = TextEditingController();
  final _accountController = TextEditingController();
  bool _loading = true;
  String? _error;
  int _page = 1;
  bool _hasMore = false;
  List<Map<String, dynamic>> _rows = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _periodController.dispose();
    _accountController.dispose();
    super.dispose();
  }

  Future<void> _load({int? page}) async {
    final targetPage = page ?? _page;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.repo.getLedger(
        accountCode: _accountController.text.trim(),
        period: _periodController.text.trim(),
        page: targetPage,
        limit: 50,
      );
      final rawRows = (data['rows'] as List?) ?? const [];
      final pagination = (data['pagination'] as Map?) ?? const {};
      if (!mounted) return;
      setState(() {
        _page = targetPage;
        _hasMore = pagination['hasMore'] == true;
        _rows = rawRows.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  double _num(dynamic v) => v is num ? v.toDouble() : (double.tryParse('${v ?? ''}') ?? 0);

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _accountController,
                  decoration: const InputDecoration(labelText: 'Account Code'),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: _periodController,
                  decoration: const InputDecoration(labelText: 'Period (YYYY-MM)'),
                ),
              ),
              IconButton(
                tooltip: 'Apply Filter',
                icon: const Icon(Icons.search),
                onPressed: () => _load(page: 1),
              ),
            ],
          ),
        ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Center(child: Text(_error!))
                  : _rows.isEmpty
                      ? const Center(child: Text('No posted General Ledger entries found.'))
                      : ListView.builder(
                          padding: const EdgeInsets.symmetric(horizontal: 12),
                          itemCount: _rows.length,
                          itemBuilder: (context, index) {
                            final r = _rows[index];
                            return Card(
                              child: ListTile(
                                title: Text('${r['accountCode']} · ${r['accountName']}'),
                                subtitle: Text(
                                  '${r['journalId']} · ${r['description'] ?? ''}\n'
                                  'DR ${formatMoney(_num(r['debitAmount']))} / CR ${formatMoney(_num(r['creditAmount']))}',
                                ),
                                isThreeLine: true,
                                trailing: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    const Text('Balance', style: TextStyle(fontSize: 11)),
                                    Text(
                                      formatMoney(_num(r['runningBalance'])),
                                      style: const TextStyle(fontWeight: FontWeight.bold),
                                    ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
        ),
        Padding(
          padding: const EdgeInsets.all(8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              TextButton(
                onPressed: _page > 1 && !_loading ? () => _load(page: _page - 1) : null,
                child: const Text('Previous'),
              ),
              Text('Page $_page'),
              TextButton(
                onPressed: _hasMore && !_loading ? () => _load(page: _page + 1) : null,
                child: const Text('Next'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _TrialBalanceTab extends StatefulWidget {
  const _TrialBalanceTab({required this.repo});
  final GltxRepository repo;

  @override
  State<_TrialBalanceTab> createState() => _TrialBalanceTabState();
}

class _TrialBalanceTabState extends State<_TrialBalanceTab> {
  final _periodController = TextEditingController();
  bool _loading = true;
  String? _error;
  Map<String, dynamic>? _report;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _periodController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await widget.repo.getTrialBalance(
        period: _periodController.text.trim(),
      );
      if (!mounted) return;
      setState(() {
        _report = data;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  double _num(dynamic v) => v is num ? v.toDouble() : (double.tryParse('${v ?? ''}') ?? 0);

  @override
  Widget build(BuildContext context) {
    final rows = ((_report?['rows'] as List?) ?? const []).whereType<Map>().toList();
    final isBalanced = _report?['isBalanced'] == true;

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _periodController,
                  decoration: const InputDecoration(labelText: 'Period (YYYY-MM, blank = All)'),
                ),
              ),
              IconButton(icon: const Icon(Icons.refresh), onPressed: _load),
            ],
          ),
        ),
        if (_report != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Card(
              color: isBalanced ? const Color(0xFFEAF6E8) : const Color(0xFFFCEAEA),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text('DR: ${formatMoney(_num(_report?['grandTotalDebit']))}'),
                    Text('CR: ${formatMoney(_num(_report?['grandTotalCredit']))}'),
                    Text(
                      isBalanced ? 'Balanced' : 'Unbalanced',
                      style: const TextStyle(fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
              ),
            ),
          ),
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
                  ? Center(child: Text(_error!))
                  : rows.isEmpty
                      ? const Center(child: Text('No posted balances for this period.'))
                      : ListView.builder(
                          padding: const EdgeInsets.all(12),
                          itemCount: rows.length,
                          itemBuilder: (context, index) {
                            final r = rows[index];
                            return Card(
                              child: ListTile(
                                title: Text('${r['accountCode']} · ${r['accountName']}'),
                                subtitle: Text('${r['accountType']}'),
                                trailing: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    if (_num(r['debitBalance']) > 0)
                                      Text('DR ${formatMoney(_num(r['debitBalance']))}'),
                                    if (_num(r['creditBalance']) > 0)
                                      Text('CR ${formatMoney(_num(r['creditBalance']))}'),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
        ),
      ],
    );
  }
}

class _PeriodsTab extends StatefulWidget {
  const _PeriodsTab({required this.repo, required this.access});
  final GltxRepository repo;
  final AccessControl access;

  @override
  State<_PeriodsTab> createState() => _PeriodsTabState();
}

class _PeriodsTabState extends State<_PeriodsTab> {
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _periods = const [];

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
      final list = await widget.repo.getPeriods();
      if (!mounted) return;
      setState(() {
        _periods = list;
        _loading = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loading = false;
      });
    }
  }

  Future<void> _showSetPeriodDialog() async {
    final periodController = TextEditingController();
    final remarksController = TextEditingController();
    String status = 'Open';
    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Manage Accounting Period'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: periodController,
                decoration: const InputDecoration(labelText: 'Period (YYYY-MM)'),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: status,
                items: const ['Open', 'Closed', 'Locked']
                    .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                    .toList(),
                onChanged: (v) => setDialogState(() => status = v ?? status),
                decoration: const InputDecoration(labelText: 'Status'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: remarksController,
                decoration: const InputDecoration(labelText: 'Remarks (optional)'),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
            ElevatedButton(
              onPressed: () async {
                try {
                  await widget.repo.setPeriodStatus(
                    period: periodController.text,
                    status: status,
                    remarks: remarksController.text,
                  );
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } on ApiException catch (e) {
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      SnackBar(content: Text(e.message), backgroundColor: const Color(0xFFA52B2B)),
                    );
                  }
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (saved == true) _load();
  }

  @override
  Widget build(BuildContext context) {
    final canAdmin = widget.access.can('05', ModuleAction.administer);
    return Scaffold(
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(child: Text(_error!))
              : _periods.isEmpty
                  ? const Center(child: Text('No explicit accounting periods configured yet (periods default to Open until closed/locked).'))
                  : ListView.builder(
                      padding: const EdgeInsets.all(12),
                      itemCount: _periods.length,
                      itemBuilder: (context, index) {
                        final p = _periods[index];
                        return Card(
                          child: ListTile(
                            title: Text((p['period'] ?? '').toString()),
                            subtitle: Text((p['remarks'] ?? '').toString()),
                            trailing: Chip(label: Text((p['status'] ?? '').toString())),
                          ),
                        );
                      },
                    ),
      floatingActionButton: canAdmin
          ? FloatingActionButton.extended(
              onPressed: _showSetPeriodDialog,
              icon: const Icon(Icons.event_note),
              label: const Text('Set Period'),
            )
          : null,
    );
  }
}
