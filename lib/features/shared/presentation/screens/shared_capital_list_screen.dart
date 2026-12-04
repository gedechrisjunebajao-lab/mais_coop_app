import 'package:flutter/material.dart';

import '../../../../core/formatting/display_format.dart';
import '../../../../core/network/api_exception.dart';
import '../../../../core/network/coop_api_client.dart';

class SharedCapitalListScreen extends StatefulWidget {
  const SharedCapitalListScreen({super.key});

  @override
  State<SharedCapitalListScreen> createState() =>
      _SharedCapitalListScreenState();
}

class _SharedCapitalListScreenState extends State<SharedCapitalListScreen> {
  final CoopApiClient _api = CoopApiClient();
  String _search = '';
  String _status = 'All';
  bool _loading = true;
  String? _error;
  List<Map<String, dynamic>> _records = const [];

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
      final payload = await _api.get('/api/cooperative/capital?page=1&limit=200');
      final raw = payload is Map<String, dynamic>
          ? (payload['records'] as List?) ?? const []
          : const [];
      if (!mounted) return;
      setState(() {
        _records = raw
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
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
        _error = 'Failed to load member capital records: $e';
        _loading = false;
      });
    }
  }

  double _num(dynamic v) => v is num ? v.toDouble() : (double.tryParse('${v ?? ''}') ?? 0);

  @override
  Widget build(BuildContext context) {
    final filtered = _records.where((record) {
      final name = (record['memberName'] ?? '').toString().toLowerCase();
      final id = (record['memberId'] ?? '').toString().toLowerCase();
      final status = (record['membershipStatus'] ?? '').toString();
      final matchesSearch = _search.isEmpty ||
          name.contains(_search.toLowerCase()) ||
          id.contains(_search.toLowerCase());
      final matchesStatus = _status == 'All' || status == _status;
      return matchesSearch && matchesStatus;
    }).toList()
      ..sort((a, b) => (_num(b['shareCapital']) + _num(b['savingsBalance']))
          .compareTo(_num(a['shareCapital']) + _num(a['savingsBalance'])));

    return Scaffold(
      appBar: AppBar(
        title: const Text('Member Capital List'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: _load,
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                TextField(
                  onChanged: (value) => setState(() => _search = value),
                  decoration: const InputDecoration(
                    hintText: 'Search member name or ID',
                    prefixIcon: Icon(Icons.search),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: ['All', 'Active', 'Inactive', 'Suspended']
                      .map(
                        (status) => ChoiceChip(
                          label: Text(status),
                          selected: _status == status,
                          onSelected: (_) => setState(() => _status = status),
                        ),
                      )
                      .toList(),
                ),
              ],
            ),
          ),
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
                              ElevatedButton(
                                onPressed: _load,
                                child: const Text('Retry'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : filtered.isEmpty
                        ? const Center(child: Text('No member capital records found.'))
                        : RefreshIndicator(
                            onRefresh: _load,
                            child: ListView.builder(
                              padding: const EdgeInsets.symmetric(horizontal: 16),
                              itemCount: filtered.length,
                              itemBuilder: (context, index) {
                                final record = filtered[index];
                                final share = _num(record['shareCapital']);
                                final savings = _num(record['savingsBalance']);
                                final loan = _num(record['outstandingLoanBalance']);
                                final status = (record['membershipStatus'] ?? 'Active').toString();
                                return Card(
                                  child: ListTile(
                                    title: Text(
                                      (record['memberName'] ?? 'Member').toString(),
                                      style: const TextStyle(fontWeight: FontWeight.w600),
                                    ),
                                    subtitle: Text(
                                      'ID: ${record['memberId'] ?? '-'} · '
                                      'Share: ${formatMoney(share)} · '
                                      'Savings: ${formatMoney(savings)} · '
                                      'Loan: ${formatMoney(loan)}',
                                    ),
                                    trailing: Chip(label: Text(status)),
                                  ),
                                );
                              },
                            ),
                          ),
          ),
        ],
      ),
    );
  }
}
