import 'package:flutter/material.dart';

import '../../../../app/dependency_injection.dart';
import '../../../../core/authorization/access_control.dart';
import '../../../../core/formatting/display_format.dart';
import '../../../../core/navigation/module_definition.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/permissions_service.dart';
import '../../../auth/domain/repositories/auth_repository.dart';
import '../../data/treasury_repository.dart';

class VtxWorkspaceScreen extends StatefulWidget {
  const VtxWorkspaceScreen({super.key, this.embedded = false});

  final bool embedded;

  @override
  State<VtxWorkspaceScreen> createState() => _VtxWorkspaceScreenState();
}

class _VtxWorkspaceScreenState extends State<VtxWorkspaceScreen> {
  final TreasuryRepository _repo = sl<TreasuryRepository>();
  AccessControl _access = AccessControl.forRole(null);
  bool _loading = true;
  bool _mutating = false;
  String? _error;
  String _search = '';
  String _statusFilter = 'All';
  List<Map<String, dynamic>> _vouchers = const [];

  static const _statuses = ['All', 'Pending', 'For Verification', 'Posted'];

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
      final items = await _repo.getVouchers(
        status: _statusFilter == 'All' ? null : _statusFilter,
      );
      if (!mounted) return;
      setState(() {
        _vouchers = items;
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
        _error = 'Failed to load vouchers: $e';
        _loading = false;
      });
    }
  }

  Future<void> _runMutation(
    String confirmTitle,
    String confirmBody,
    Future<void> Function() action,
    String successMessage,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(confirmTitle),
        content: Text(confirmBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _mutating = true);
    try {
      await action();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(successMessage)),
      );
      await _load();
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message), backgroundColor: const Color(0xFFA52B2B)),
      );
    } finally {
      if (mounted) setState(() => _mutating = false);
    }
  }

  Future<void> _showCreateDialog() async {
    final memberController = TextEditingController();
    final amountController = TextEditingController();
    final refController = TextEditingController(
      text: 'VTX-${DateTime.now().millisecondsSinceEpoch}',
    );
    final descController = TextEditingController();
    final loanIdController = TextEditingController();
    String voucherType = 'Receipt';
    String transactionType = 'Share Capital Contribution';
    String paymentMethod = 'Cash';

    final created = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: const Text('Create Treasury Voucher'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: memberController,
                  decoration: const InputDecoration(labelText: 'Member ID (e.g. MEM-001)'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: voucherType,
                  items: const ['Receipt', 'Disbursement']
                      .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                      .toList(),
                  onChanged: (v) => setDialogState(() => voucherType = v ?? voucherType),
                  decoration: const InputDecoration(labelText: 'Voucher Type'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: transactionType,
                  items: const [
                    'Share Capital Contribution',
                    'Savings Deposit',
                    'Loan Repayment',
                    'Savings Withdrawal',
                  ]
                      .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                      .toList(),
                  onChanged: (v) => setDialogState(() => transactionType = v ?? transactionType),
                  decoration: const InputDecoration(labelText: 'Transaction Type'),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<String>(
                  initialValue: paymentMethod,
                  items: const ['Cash', 'Check', 'Bank Transfer', 'GCash']
                      .map((v) => DropdownMenuItem(value: v, child: Text(v)))
                      .toList(),
                  onChanged: (v) => setDialogState(() => paymentMethod = v ?? paymentMethod),
                  decoration: const InputDecoration(labelText: 'Payment Method'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: amountController,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  decoration: const InputDecoration(labelText: 'Amount (₱)'),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: refController,
                  decoration: const InputDecoration(labelText: 'Reference Number'),
                ),
                if (transactionType == 'Loan Repayment') ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: loanIdController,
                    decoration: const InputDecoration(labelText: 'Related Loan ID'),
                  ),
                ],
                const SizedBox(height: 8),
                TextField(
                  controller: descController,
                  decoration: const InputDecoration(labelText: 'Description'),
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
                  await _repo.createVoucher(
                    memberId: memberController.text,
                    transactionType: transactionType,
                    voucherType: voucherType,
                    amount: amountController.text,
                    paymentMethod: paymentMethod,
                    referenceNumber: refController.text,
                    description: descController.text,
                    relatedLoanId: loanIdController.text,
                    idempotencyKey: 'vtx-${refController.text.trim()}',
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
              child: const Text('Create Voucher'),
            ),
          ],
        ),
      ),
    );

    if (created == true) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Voucher created and persisted.')),
        );
      }
      await _load();
    }
  }

  double _num(dynamic v) => v is num ? v.toDouble() : (double.tryParse('${v ?? ''}') ?? 0);

  @override
  Widget build(BuildContext context) {
    final canCreate = _access.can('03', ModuleAction.create);
    final canVerify = _access.can('03', ModuleAction.verify);
    final canPost = _access.can('03', ModuleAction.post);

    final filtered = _vouchers.where((v) {
      final q = _search.trim().toLowerCase();
      if (q.isEmpty) return true;
      return (v['referenceNumber'] ?? '').toString().toLowerCase().contains(q) ||
          (v['memberId'] ?? '').toString().toLowerCase().contains(q) ||
          (v['transactionType'] ?? '').toString().toLowerCase().contains(q) ||
          (v['id'] ?? '').toString().toLowerCase().contains(q);
    }).toList();

    final body = Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      onChanged: (val) => setState(() => _search = val),
                      decoration: const InputDecoration(
                        hintText: 'Search voucher ref, member ID, or type...',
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
                  children: _statuses
                      .map(
                        (s) => Padding(
                          padding: const EdgeInsets.only(right: 8),
                          child: ChoiceChip(
                            label: Text(s),
                            selected: _statusFilter == s,
                            onSelected: (_) {
                              setState(() => _statusFilter = s);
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
                      ? const Center(child: Text('No voucher records found.'))
                      : RefreshIndicator(
                          onRefresh: _load,
                          child: ListView.builder(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            itemCount: filtered.length,
                            itemBuilder: (context, index) {
                              final v = filtered[index];
                              final id = (v['id'] ?? '').toString();
                              final status = (v['status'] ?? 'Pending').toString();
                              final amount = _num(v['amount']);
                              return Card(
                                margin: const EdgeInsets.only(bottom: 10),
                                child: Padding(
                                  padding: const EdgeInsets.all(12),
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                        children: [
                                          Expanded(
                                            child: Text(
                                              '${v['voucherType'] ?? 'Receipt'} · ${v['referenceNumber'] ?? id}',
                                              style: const TextStyle(
                                                fontFamily: 'Outfit',
                                                fontWeight: FontWeight.w600,
                                                fontSize: 15,
                                              ),
                                            ),
                                          ),
                                          Chip(label: Text(status)),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        '${v['transactionType'] ?? ''} · Member ${v['memberId'] ?? '-'} · ${v['paymentMethod'] ?? ''}',
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        formatMoney(amount),
                                        style: const TextStyle(
                                          fontFamily: 'Outfit',
                                          fontWeight: FontWeight.bold,
                                          fontSize: 16,
                                          color: Color(0xFF2A7C13),
                                        ),
                                      ),
                                      if ((v['description'] ?? '').toString().isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        Text(v['description'].toString()),
                                      ],
                                      if ((canVerify && status == 'Pending') ||
                                          (canPost && status == 'For Verification')) ...[
                                        const SizedBox(height: 8),
                                        Row(
                                          mainAxisAlignment: MainAxisAlignment.end,
                                          children: [
                                            if (canVerify && status == 'Pending')
                                              ElevatedButton(
                                                onPressed: _mutating
                                                    ? null
                                                    : () => _runMutation(
                                                          'Verify Voucher',
                                                          'Verify voucher ${v['referenceNumber'] ?? id}?',
                                                          () => _repo.verifyVoucher(id),
                                                          'Voucher verified.',
                                                        ),
                                                child: const Text('Verify'),
                                              ),
                                            if (canPost && status == 'For Verification')
                                              ElevatedButton(
                                                onPressed: _mutating
                                                    ? null
                                                    : () => _runMutation(
                                                          'Post Voucher',
                                                          'Post verified voucher ${v['referenceNumber'] ?? id}?',
                                                          () => _repo.postVoucher(id),
                                                          'Voucher posted.',
                                                        ),
                                                child: const Text('Post'),
                                              ),
                                          ],
                                        ),
                                      ],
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
                label: const Text('New Voucher'),
              ),
            ),
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('03 VTX — Voucher Explorer')),
      body: body,
      floatingActionButton: canCreate
          ? FloatingActionButton.extended(
              onPressed: _showCreateDialog,
              icon: const Icon(Icons.add),
              label: const Text('New Voucher'),
            )
          : null,
    );
  }
}
