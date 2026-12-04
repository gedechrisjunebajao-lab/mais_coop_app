import 'package:flutter/material.dart';

import '../../../../app/dependency_injection.dart';
import '../../../../core/formatting/display_format.dart';
import '../../domain/repositories/bookkeeping_repository.dart';

class BookkeepingRecordScreen extends StatefulWidget {
  const BookkeepingRecordScreen({super.key});

  @override
  State<BookkeepingRecordScreen> createState() => _BookkeepingRecordScreenState();
}

class _BookkeepingRecordScreenState extends State<BookkeepingRecordScreen> {
  String _searchQuery = '';
  String _selectedCategory = 'All';
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _records = const [];

  final List<String> _categories = const [
    'All',
    'Under Review',
    'Verified',
    'Approved',
    'Active',
    'Returned',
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
      final records = await sl<BookkeepingRepository>().getApplications();
      if (!mounted) return;
      setState(() {
        _records = records;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load bookkeeping records: $e';
        _loading = false;
      });
    }
  }

  String _memberName(Map<String, dynamic> record) {
    final user = record['userId'];
    if (user is Map) {
      final name = [user['firstName'], user['middleName'], user['lastName']]
          .where((p) => p != null && p.toString().trim().isNotEmpty)
          .join(' ');
      if (name.isNotEmpty) return name;
    }
    return record['memberId']?.toString() ?? 'Member';
  }

  double _num(dynamic v) => v is num ? v.toDouble() : (double.tryParse('${v ?? ''}') ?? 0);

  @override
  Widget build(BuildContext context) {
    final filtered = _records.where((r) {
      final id = (r['loanId'] ?? '').toString().toLowerCase();
      final memberId = (r['memberId'] ?? '').toString().toLowerCase();
      final name = _memberName(r).toLowerCase();
      final status = (r['status'] ?? '').toString();
      final matchesSearch = _searchQuery.isEmpty ||
          id.contains(_searchQuery.toLowerCase()) ||
          memberId.contains(_searchQuery.toLowerCase()) ||
          name.contains(_searchQuery.toLowerCase());
      final matchesCategory = _selectedCategory == 'All' || status == _selectedCategory;
      return matchesSearch && matchesCategory;
    }).toList();

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Expanded(
                  child: Text(
                    'Bookkeeping & Financial Records',
                    style: TextStyle(
                      fontFamily: 'Outfit',
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF172014),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh',
                  icon: const Icon(Icons.refresh),
                  onPressed: _load,
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'Persisted financial records and loan verification status from the backend.',
              style: TextStyle(fontFamily: 'Open Sans', fontSize: 13, color: Color(0xFF4C5549)),
            ),
            const SizedBox(height: 12),
            TextField(
              onChanged: (val) => setState(() => _searchQuery = val),
              decoration: InputDecoration(
                hintText: 'Search by loan ID or member...',
                prefixIcon: const Icon(Icons.search, color: Color(0xFF70796D)),
                filled: true,
                fillColor: const Color(0xFFEEF1EC),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: _categories
                    .map(
                      (cat) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(cat),
                          selected: _selectedCategory == cat,
                          onSelected: (_) => setState(() => _selectedCategory = cat),
                        ),
                      ),
                    )
                    .toList(),
              ),
            ),
            const SizedBox(height: 12),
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
                          ? const Center(child: Text('No bookkeeping records found.'))
                          : RefreshIndicator(
                              onRefresh: _load,
                              child: ListView.builder(
                                itemCount: filtered.length,
                                itemBuilder: (context, index) {
                                  final r = filtered[index];
                                  final amount = _num(r['approvedAmount'] ?? r['requestedAmount']);
                                  return Card(
                                    margin: const EdgeInsets.only(bottom: 10),
                                    child: ListTile(
                                      title: Text('${_memberName(r)} (${r['loanId'] ?? '-'})'),
                                      subtitle: Text(
                                        'Amount: ${formatMoney(amount)} · Balance: ${formatMoney(_num(r['remainingBalance']))}',
                                      ),
                                      trailing: Chip(label: Text((r['status'] ?? 'Unknown').toString())),
                                    ),
                                  );
                                },
                              ),
                            ),
            ),
          ],
        ),
      ),
    );
  }
}
