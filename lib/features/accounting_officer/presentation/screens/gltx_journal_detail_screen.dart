import 'package:flutter/material.dart';

import '../../../../app/dependency_injection.dart';
import '../../../../core/authorization/access_control.dart';
import '../../../../core/formatting/display_format.dart';
import '../../../../core/navigation/module_definition.dart';
import '../../../../core/network/api_exception.dart';
import '../../data/gltx_repository.dart';
import 'gltx_journal_form_screen.dart';

class GltxJournalDetailScreen extends StatefulWidget {
  const GltxJournalDetailScreen({
    super.key,
    required this.journalId,
    required this.access,
  });

  final String journalId;
  final AccessControl access;

  @override
  State<GltxJournalDetailScreen> createState() => _GltxJournalDetailScreenState();
}

class _GltxJournalDetailScreenState extends State<GltxJournalDetailScreen> {
  final GltxRepository _repo = sl<GltxRepository>();
  bool _loading = true;
  bool _mutating = false;
  String? _error;
  Map<String, dynamic>? _journal;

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
      final data = await _repo.getJournal(widget.journalId);
      if (!mounted) return;
      setState(() {
        _journal = data;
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

  Future<void> _runConfirmedAction({
    required String title,
    required String message,
    required Future<void> Function(String remarks) action,
    bool requireRemarks = false,
  }) async {
    final remarksController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(message),
            const SizedBox(height: 12),
            TextField(
              controller: remarksController,
              decoration: InputDecoration(
                labelText: requireRemarks ? 'Remarks (required)' : 'Remarks (optional)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              if (requireRemarks && remarksController.text.trim().isEmpty) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(content: Text('Remarks are required.')),
                );
                return;
              }
              Navigator.pop(ctx, true);
            },
            child: const Text('Confirm'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    setState(() => _mutating = true);
    try {
      await action(remarksController.text.trim());
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Journal workflow updated.')),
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

  double _num(dynamic v) => v is num ? v.toDouble() : (double.tryParse('${v ?? ''}') ?? 0);

  @override
  Widget build(BuildContext context) {
    final journal = _journal;
    final status = (journal?['status'] ?? '').toString();
    final number = (journal?['journalNumber'] ?? widget.journalId).toString();
    final lines = ((journal?['lines'] as List?) ?? const []).whereType<Map>().toList();
    final history = ((journal?['stageHistory'] as List?) ?? const []).whereType<Map>().toList();

    return Scaffold(
      appBar: AppBar(title: Text('Journal $number')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error!),
                      const SizedBox(height: 12),
                      ElevatedButton(onPressed: _load, child: const Text('Retry')),
                    ],
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (_mutating) const LinearProgressIndicator(),
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  number,
                                  style: const TextStyle(fontFamily: 'Outfit', fontSize: 18, fontWeight: FontWeight.bold),
                                ),
                                Chip(label: Text(status)),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text((journal?['description'] ?? '').toString()),
                            const SizedBox(height: 6),
                            Text('Period: ${journal?['accountingPeriod'] ?? '-'} · Date: ${(journal?['journalDate'] ?? '').toString().split('T').first}'),
                            const SizedBox(height: 8),
                            Text(
                              'Total Debit: ${formatMoney(_num(journal?['totalDebit']))} · Total Credit: ${formatMoney(_num(journal?['totalCredit']))}',
                              style: const TextStyle(fontWeight: FontWeight.w600),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Journal Lines',
                      style: TextStyle(fontFamily: 'Outfit', fontSize: 16, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    ...lines.map(
                      (l) => Card(
                        child: ListTile(
                          title: Text('${l['accountCode']} · ${l['accountName']}'),
                          subtitle: Text('${l['accountType'] ?? ''} (${l['normalBalance'] ?? ''})'),
                          trailing: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              if (_num(l['debitAmount']) > 0)
                                Text('DR ${formatMoney(_num(l['debitAmount']))}'),
                              if (_num(l['creditAmount']) > 0)
                                Text('CR ${formatMoney(_num(l['creditAmount']))}'),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    _buildActions(status, number, journal!),
                    const SizedBox(height: 16),
                    const Text(
                      'Workflow History',
                      style: TextStyle(fontFamily: 'Outfit', fontSize: 16, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 8),
                    ...history.map(
                      (h) => ListTile(
                        dense: true,
                        leading: const Icon(Icons.history),
                        title: Text('${h['status']} (${h['role']})'),
                        subtitle: Text('${h['remarks'] ?? ''} · ${(h['at'] ?? '').toString().split('.').first}'),
                      ),
                    ),
                  ],
                ),
    );
  }

  Widget _buildActions(String status, String number, Map<String, dynamic> journal) {
    final buttons = <Widget>[];

    if (status == 'Draft' && widget.access.can('05', ModuleAction.edit)) {
      buttons.add(
        OutlinedButton(
          onPressed: _mutating
              ? null
              : () async {
                  final edited = await Navigator.push<bool>(
                    context,
                    MaterialPageRoute(
                      builder: (_) => GltxJournalFormScreen(existingJournal: journal),
                    ),
                  );
                  if (edited == true) _load();
                },
          child: const Text('Edit Draft'),
        ),
      );
    }

    if (status == 'Draft' && widget.access.can('05', ModuleAction.create)) {
      buttons.add(
        ElevatedButton(
          onPressed: _mutating
              ? null
              : () => _runConfirmedAction(
                    title: 'Submit for Verification',
                    message: 'Submit $number for Bookkeeper verification?',
                    action: (r) => _repo.submitForVerification(number, remarks: r),
                  ),
          child: const Text('Submit for Verification'),
        ),
      );
    }

    if (status == 'For Verification' && widget.access.can('05', ModuleAction.verify)) {
      buttons.addAll([
        OutlinedButton(
          onPressed: _mutating
              ? null
              : () => _runConfirmedAction(
                    title: 'Return to Draft',
                    message: 'Return $number to Draft for corrections?',
                    requireRemarks: true,
                    action: (r) => _repo.returnJournal(number, remarks: r),
                  ),
          child: const Text('Return to Draft'),
        ),
        ElevatedButton(
          onPressed: _mutating
              ? null
              : () => _runConfirmedAction(
                    title: 'Verify Journal',
                    message: 'Mark $number as Verified?',
                    action: (r) => _repo.verifyJournal(number, remarks: r),
                  ),
          child: const Text('Verify'),
        ),
      ]);
    }

    if (status == 'Verified' && widget.access.can('05', ModuleAction.verify)) {
      buttons.addAll([
        OutlinedButton(
          onPressed: _mutating
              ? null
              : () => _runConfirmedAction(
                    title: 'Return to Draft',
                    message: 'Return $number to Draft?',
                    requireRemarks: true,
                    action: (r) => _repo.returnJournal(number, remarks: r),
                  ),
          child: const Text('Return to Draft'),
        ),
        ElevatedButton(
          onPressed: _mutating
              ? null
              : () => _runConfirmedAction(
                    title: 'Submit for Approval',
                    message: 'Submit verified journal $number for Accounting Officer approval?',
                    action: (r) => _repo.submitForApproval(number, remarks: r),
                  ),
          child: const Text('Submit for Approval'),
        ),
      ]);
    }

    if (status == 'For Approval' && widget.access.can('05', ModuleAction.approve)) {
      buttons.addAll([
        OutlinedButton(
          onPressed: _mutating
              ? null
              : () => _runConfirmedAction(
                    title: 'Return to Draft',
                    message: 'Return $number to Draft?',
                    requireRemarks: true,
                    action: (r) => _repo.returnJournal(number, remarks: r),
                  ),
          child: const Text('Return to Draft'),
        ),
        ElevatedButton(
          onPressed: _mutating
              ? null
              : () => _runConfirmedAction(
                    title: 'Approve Journal',
                    message: 'Approve $number for posting? (Backend enforces separation of duties.)',
                    action: (r) => _repo.approveJournal(number, remarks: r),
                  ),
          child: const Text('Approve'),
        ),
      ]);
    }

    if (status == 'Approved' && widget.access.can('05', ModuleAction.post)) {
      buttons.add(
        ElevatedButton(
          onPressed: _mutating
              ? null
              : () => _runConfirmedAction(
                    title: 'Post to General Ledger',
                    message: 'Post $number to General Ledger? Posted journals are immutable.',
                    action: (r) => _repo.postJournal(
                      number,
                      remarks: r,
                      idempotencyKey: 'post-$number-${DateTime.now().millisecondsSinceEpoch}',
                    ),
                  ),
          child: const Text('Post to General Ledger'),
        ),
      );
    }

    if (buttons.isEmpty) return const SizedBox.shrink();
    return Wrap(spacing: 10, runSpacing: 10, children: buttons);
  }
}
