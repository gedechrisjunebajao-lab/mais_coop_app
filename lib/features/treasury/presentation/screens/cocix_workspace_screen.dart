import 'package:flutter/material.dart';

import '../../../../app/dependency_injection.dart';
import '../../../../core/authorization/access_control.dart';
import '../../../../core/formatting/display_format.dart';
import '../../../../core/navigation/module_definition.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/permissions_service.dart';
import '../../../auth/domain/repositories/auth_repository.dart';
import '../../data/treasury_repository.dart';

class CocixWorkspaceScreen extends StatefulWidget {
  const CocixWorkspaceScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<CocixWorkspaceScreen> createState() => _CocixWorkspaceScreenState();
}

class _CocixWorkspaceScreenState extends State<CocixWorkspaceScreen> {
  final TreasuryRepository _repo = sl<TreasuryRepository>();
  AccessControl _access = AccessControl.forRole(null);
  bool _loading = true;
  bool _mutating = false;
  String? _error;
  String _search = '';
  String _clearingFilter = 'All';
  List<Map<String, dynamic>> _checks = const [];

  static const _clearingStatuses = [
    'All',
    'Recorded',
    'Deposited',
    'Clearing',
    'Cleared',
    'Returned',
    'Bounced',
  ];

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
    await _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await _repo.getChecks(
        clearingStatus: _clearingFilter == 'All' ? null : _clearingFilter,
      );
      if (!mounted) return;
      setState(() {
        _checks = items;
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
        _error = 'Failed to load checks: $e';
        _loading = false;
      });
    }
  }

  Future<void> _showCreateDialog() async {
    final checkController = TextEditingController();
    final bankController = TextEditingController();
    final amountController = TextEditingController();
    final memberController = TextEditingController();
    final descController = TextEditingController();

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Record Check / Cash Item'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: memberController,
                decoration: const InputDecoration(labelText: 'Member ID (e.g. MEM-001)'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: checkController,
                decoration: const InputDecoration(labelText: 'Check Number'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: bankController,
                decoration: const InputDecoration(labelText: 'Drawer Bank'),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: amountController,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: 'Amount (₱)'),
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
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              try {
                await _repo.createCheck(
                  checkNumber: checkController.text,
                  drawerBank: bankController.text,
                  amount: amountController.text,
                  memberId: memberController.text,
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
            child: const Text('Record Check'),
          ),
        ],
      ),
    );

    if (created == true) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Check item recorded.')),
        );
      }
      await _load();
    }
  }

  Future<void> _showUpdateStatusDialog(Map<String, dynamic> check) async {
    final id = (check['id'] ?? '').toString();
    String selected = (check['clearingStatus'] ?? 'Recorded').toString();
    final updated = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('Update Check #${check['checkNumber']}'),
          content: DropdownButtonFormField<String>(
            initialValue: selected,
            items: _clearingStatuses
                .where((s) => s != 'All')
                .map((s) => DropdownMenuItem(value: s, child: Text(s)))
                .toList(),
            onChanged: (v) => setDialogState(() => selected = v ?? selected),
            decoration: const InputDecoration(labelText: 'Clearing Status'),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () async {
                setState(() => _mutating = true);
                try {
                  await _repo.updateCheckStatus(
                    transactionId: id,
                    clearingStatus: selected,
                  );
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } on ApiException catch (e) {
                  if (ctx.mounted) {
                    ScaffoldMessenger.of(ctx).showSnackBar(
                      SnackBar(content: Text(e.message), backgroundColor: const Color(0xFFA52B2B)),
                    );
                  }
                } finally {
                  if (mounted) setState(() => _mutating = false);
                }
              },
              child: const Text('Update'),
            ),
          ],
        ),
      ),
    );

    if (updated == true) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Check clearing status updated.')),
        );
      }
      await _load();
    }
  }

  double _num(dynamic v) => v is num ? v.toDouble() : (double.tryParse('${v ?? ''}') ?? 0);

  @override
  Widget build(BuildContext context) {
    final canCreate = _access.can('04', ModuleAction.create);
    final canEdit = _access.can('04', ModuleAction.edit);

    final filtered = _checks.where((c) {
      final q = _search.trim().toLowerCase();
      if (q.isEmpty) return true;
      return (c['checkNumber'] ?? '').toString().toLowerCase().contains(q) ||
          (c['drawerBank'] ?? '').toString().toLowerCase().contains(q) ||
          (c['memberId'] ?? '').toString().toLowerCase().contains(q);
    }).toList();

    final body = Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      onChanged: (val) => setState(() => _search = val),
                      decoration: const InputDecoration(
                        hintText: 'Search check #, bank, or member ID...',
                        prefixIcon: Icon(Icons.search),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton(
                    tooltip: 'Refresh',
                    icon: const Icon(Icons.refresh),
                    onPressed: _load,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: _clearingStatuses
                      .map(
                        (s) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(s),
                            selected: _clearingFilter == s,
                            onSelected: (_) {
                              setState(() => _clearingFilter = s);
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
        if (_mutating) const LinearProgressIndicator(),
        Expanded(
          child: _loading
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
                            ElevatedButton(onPressed: _load, child: const Text('Retry')),
                          ],
                        ),
                      ),
                    )
                  : filtered.isEmpty
                      ? const Center(child: Text('No check records found.'))
                      : RefreshIndicator(
                          onRefresh: _load,
                          child: ListView.builder(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            itemCount: filtered.length,
                            itemBuilder: (context, index) {
                              final c = filtered[index];
                              return Card(
                                margin: const EdgeInsets.only(bottom: 10),
                                child: ListTile(
                                  title: Text(
                                    'Check #${c['checkNumber'] ?? '-'} · ${c['drawerBank'] ?? ''}',
                                    style: const TextStyle(fontWeight: FontWeight.w600),
                                  ),
                                  subtitle: Text(
                                    'Member ${c['memberId'] ?? '-'} · ${formatMoney(_num(c['amount']))}',
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Chip(label: Text((c['clearingStatus'] ?? 'Recorded').toString())),
                                      if (canEdit)
                                        IconButton(
                                          tooltip: 'Update Clearing Status',
                                          icon: const Icon(Icons.edit_outlined),
                                          onPressed: () => _showUpdateStatusDialog(c),
                                        ),
                                    ],
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
        ),
      ],
    );

    if (widget.embedded) {
      return Stack(
        children: [
          body,
          if (canCreate)
            Positioned(
              right: 16,
              bottom: 16,
              child: FloatingActionButton.extended(
                onPressed: _showCreateDialog,
                icon: const Icon(Icons.add),
                label: const Text('Record Check'),
              ),
            ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('04 COCIX — Checks & Cash Items')),
      body: body,
      floatingActionButton: canCreate
          ? FloatingActionButton.extended(
              onPressed: _showCreateDialog,
              icon: const Icon(Icons.add),
              label: const Text('Record Check'),
            )
          : null,
    );
  }
}
