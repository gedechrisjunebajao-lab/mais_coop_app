import 'package:flutter/material.dart';

import '../../../../app/dependency_injection.dart';
import '../../../../core/formatting/display_format.dart';
import '../../../../core/network/api_exception.dart';
import '../../data/gltx_repository.dart';

class GltxJournalFormScreen extends StatefulWidget {
  const GltxJournalFormScreen({super.key, this.existingJournal});

  final Map<String, dynamic>? existingJournal;

  @override
  State<GltxJournalFormScreen> createState() => _GltxJournalFormScreenState();
}

class _LineDraft {
  _LineDraft({
    this.accountCode,
    String debit = '0.00',
    String credit = '0.00',
  })  : debitController = TextEditingController(text: debit),
        creditController = TextEditingController(text: credit);

  String? accountCode;
  final TextEditingController debitController;
  final TextEditingController creditController;

  void dispose() {
    debitController.dispose();
    creditController.dispose();
  }
}

class _GltxJournalFormScreenState extends State<GltxJournalFormScreen> {
  final GltxRepository _repo = sl<GltxRepository>();
  final _descController = TextEditingController();
  final _periodController = TextEditingController();
  final _dateController = TextEditingController();

  bool _loadingAccounts = true;
  bool _saving = false;
  String? _error;
  List<Map<String, dynamic>> _accounts = const [];
  final List<_LineDraft> _lines = [];

  @override
  void initState() {
    super.initState();
    final existing = widget.existingJournal;
    if (existing != null) {
      _descController.text = (existing['description'] ?? '').toString();
      _periodController.text = (existing['accountingPeriod'] ?? '').toString();
      final rawDate = (existing['journalDate'] ?? '').toString();
      _dateController.text = rawDate.length >= 10 ? rawDate.substring(0, 10) : '';
      final rawLines = (existing['lines'] as List?) ?? const [];
      for (final l in rawLines.whereType<Map>()) {
        _lines.add(_LineDraft(
          accountCode: l['accountCode']?.toString(),
          debit: '${l['debitAmount'] ?? 0}',
          credit: '${l['creditAmount'] ?? 0}',
        ));
      }
    } else {
      final now = DateTime.now().toUtc();
      final y = now.year.toString().padLeft(4, '0');
      final m = now.month.toString().padLeft(2, '0');
      final d = now.day.toString().padLeft(2, '0');
      _periodController.text = '$y-$m';
      _dateController.text = '$y-$m-$d';
      _lines.addAll([_LineDraft(), _LineDraft()]);
    }
    _loadAccounts();
  }

  @override
  void dispose() {
    _descController.dispose();
    _periodController.dispose();
    _dateController.dispose();
    for (final line in _lines) {
      line.dispose();
    }
    super.dispose();
  }

  Future<void> _loadAccounts() async {
    setState(() {
      _loadingAccounts = true;
      _error = null;
    });
    try {
      final accounts = await _repo.getAccounts(active: true);
      if (!mounted) return;
      setState(() {
        _accounts = accounts;
        _loadingAccounts = false;
      });
    } on ApiException catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.message;
        _loadingAccounts = false;
      });
    }
  }

  double _parseAmt(TextEditingController c) => double.tryParse(c.text.trim()) ?? 0;

  double get _totalDebit => _lines.fold(0, (sum, l) => sum + _parseAmt(l.debitController));
  double get _totalCredit => _lines.fold(0, (sum, l) => sum + _parseAmt(l.creditController));

  Future<void> _save({bool submitForVerification = false}) async {
    setState(() => _saving = true);
    try {
      final payloadLines = _lines
          .map((l) => {
                'accountCode': l.accountCode ?? '',
                'debitAmount': l.debitController.text.trim().isEmpty
                    ? '0'
                    : l.debitController.text.trim(),
                'creditAmount': l.creditController.text.trim().isEmpty
                    ? '0'
                    : l.creditController.text.trim(),
              })
          .toList();

      Map<String, dynamic> saved;
      final existing = widget.existingJournal;
      if (existing != null) {
        saved = await _repo.updateDraftJournal(
          (existing['journalNumber'] ?? existing['id']).toString(),
          description: _descController.text,
          accountingPeriod: _periodController.text,
          journalDate: _dateController.text,
          lines: payloadLines,
        );
      } else {
        saved = await _repo.createJournal(
          description: _descController.text,
          accountingPeriod: _periodController.text,
          journalDate: _dateController.text,
          lines: payloadLines,
          idempotencyKey: 'jrn-${DateTime.now().millisecondsSinceEpoch}',
        );
      }

      if (submitForVerification) {
        final id = (saved['journalNumber'] ?? saved['id']).toString();
        await _repo.submitForVerification(id);
      }

      if (!mounted) return;
      Navigator.pop(context, true);
    } on ApiException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.message), backgroundColor: const Color(0xFFA52B2B)),
      );
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existingJournal != null;
    final diff = (_totalDebit - _totalCredit).abs();

    return Scaffold(
      appBar: AppBar(
        title: Text(isEdit ? 'Edit Draft Journal' : 'Prepare Journal Entry'),
      ),
      body: _loadingAccounts
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(_error!),
                      const SizedBox(height: 12),
                      ElevatedButton(onPressed: _loadAccounts, child: const Text('Retry')),
                    ],
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.all(16),
                  children: [
                    TextField(
                      controller: _descController,
                      decoration: const InputDecoration(labelText: 'Journal Description'),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _dateController,
                            decoration: const InputDecoration(labelText: 'Journal Date (YYYY-MM-DD)'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: _periodController,
                            decoration: const InputDecoration(labelText: 'Period (YYYY-MM)'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Journal Lines',
                          style: TextStyle(fontFamily: 'Outfit', fontSize: 16, fontWeight: FontWeight.w600),
                        ),
                        TextButton.icon(
                          onPressed: () => setState(() => _lines.add(_LineDraft())),
                          icon: const Icon(Icons.add),
                          label: const Text('Add Line'),
                        ),
                      ],
                    ),
                    ...List.generate(_lines.length, (i) {
                      final line = _lines[i];
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: DropdownButtonFormField<String>(
                                      initialValue: line.accountCode,
                                      isExpanded: true,
                                      items: _accounts
                                          .map(
                                            (a) => DropdownMenuItem(
                                              value: a['accountCode'].toString(),
                                              child: Text('${a['accountCode']} · ${a['accountName']}'),
                                            ),
                                          )
                                          .toList(),
                                      onChanged: (v) => setState(() => line.accountCode = v),
                                      decoration: InputDecoration(labelText: 'Account (Line ${i + 1})'),
                                    ),
                                  ),
                                  if (_lines.length > 2)
                                    IconButton(
                                      icon: const Icon(Icons.delete_outline),
                                      onPressed: () => setState(() {
                                        _lines.removeAt(i).dispose();
                                      }),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Expanded(
                                    child: TextField(
                                      controller: line.debitController,
                                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                      onChanged: (_) => setState(() {}),
                                      decoration: const InputDecoration(labelText: 'Debit (₱)'),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: TextField(
                                      controller: line.creditController,
                                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                                      onChanged: (_) => setState(() {}),
                                      decoration: const InputDecoration(labelText: 'Credit (₱)'),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                    const SizedBox(height: 8),
                    Card(
                      color: diff < 0.005 && _totalDebit > 0
                          ? const Color(0xFFEAF6E8)
                          : const Color(0xFFFFF4D6),
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text('Debit: ${formatMoney(_totalDebit)}'),
                            Text('Credit: ${formatMoney(_totalCredit)}'),
                            Text(
                              diff < 0.005 && _totalDebit > 0 ? 'Balanced' : 'Diff: ${formatMoney(diff)}',
                              style: const TextStyle(fontWeight: FontWeight.bold),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: _saving ? null : () => _save(submitForVerification: false),
                            child: const Text('Save Draft'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: ElevatedButton(
                            onPressed: _saving ? null : () => _save(submitForVerification: true),
                            child: const Text('Submit for Verification'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
    );
  }
}
