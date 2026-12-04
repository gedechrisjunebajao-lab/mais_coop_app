import 'package:flutter/material.dart';
import '../../data/loan_application_store.dart';
import 'loan_officer_review_detail_screen.dart';

class LoanOfficerRecordScreen extends StatefulWidget {
  const LoanOfficerRecordScreen({super.key});

  @override
  State<LoanOfficerRecordScreen> createState() => _LoanOfficerRecordScreenState();
}

class _LoanOfficerRecordScreenState extends State<LoanOfficerRecordScreen> {
  String _searchQuery = '';
  String _selectedCategory = 'All Records';

  final List<String> _categories = [
    'All Records',
    'Reviewed',
    'Eligible',
    'Returned',
    'Recommended',
  ];

  @override
  void initState() {
    super.initState();
    loanAppStore.addListener(_onStoreChanged);
  }

  @override
  void dispose() {
    loanAppStore.removeListener(_onStoreChanged);
    super.dispose();
  }

  void _onStoreChanged() {
    if (mounted) setState(() {});
  }

  List<LoanApplicationModel> get _records {
    return loanAppStore.applications.where((app) {
      final matchesSearch = _searchQuery.isEmpty ||
          app.memberName.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          app.id.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          app.loanProduct.toLowerCase().contains(_searchQuery.toLowerCase());

      if (_selectedCategory == 'All Records') return matchesSearch;
      if (_selectedCategory == 'Reviewed') return matchesSearch && (app.status == 'Under Review' || app.status == 'Eligible' || app.status == 'Recommended');
      return matchesSearch && app.status.toLowerCase() == _selectedCategory.toLowerCase();
    }).toList();
  }

  void _exportRecords() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Record export is not available from the server yet.'),
      ),
    );
  }

  void _printRecords() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Printing and PDF generation are not available from the server yet.',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final list = _records;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Loan Application Records',
                  style: TextStyle(
                    fontFamily: 'Outfit',
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF172014),
                  ),
                ),
                Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.download, color: Color(0xFF2A7C13)),
                      tooltip: 'Export Records',
                      onPressed: _exportRecords,
                    ),
                    IconButton(
                      icon: const Icon(Icons.print, color: Color(0xFF172014)),
                      tooltip: 'Print Records',
                      onPressed: _printRecords,
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'Complete audit trail and historical record of applications processed by Loan Officers.',
              style: TextStyle(
                fontFamily: 'Open Sans',
                fontSize: 13,
                color: Color(0xFF4C5549),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              onChanged: (val) => setState(() => _searchQuery = val),
              decoration: InputDecoration(
                hintText: 'Search records by name, ID, or loan product...',
                prefixIcon: const Icon(Icons.search, color: Color(0xFF70796D)),
                filled: true,
                fillColor: const Color(0xFFEEF1EC),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                contentPadding: const EdgeInsets.symmetric(horizontal: 16),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: _categories.map((cat) {
                  final isSelected = _selectedCategory == cat;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(cat),
                      selected: isSelected,
                      onSelected: (_) => setState(() => _selectedCategory = cat),
                      selectedColor: const Color(0xFF172014),
                      labelStyle: TextStyle(
                        fontFamily: 'Open Sans',
                        fontSize: 12,
                        color: isSelected ? Colors.white : const Color(0xFF172014),
                        fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: list.isEmpty
                  ? const Center(child: Text('No records match the current filter.'))
                  : ListView.builder(
                      itemCount: list.length,
                      itemBuilder: (context, index) {
                        final item = list[index];
                        return Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: const BorderSide(color: Color(0xFFD7DED3)),
                          ),
                          elevation: 0,
                          child: ListTile(
                            contentPadding: const EdgeInsets.all(16),
                            title: Text(
                              item.memberName,
                              style: const TextStyle(fontFamily: 'Outfit', fontWeight: FontWeight.bold, fontSize: 16),
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const SizedBox(height: 4),
                                Text('${item.id} • ${item.loanProduct} • ₱${item.requestedAmount.toStringAsFixed(0)}'),
                                const SizedBox(height: 2),
                                Text('Status: ${item.status} | Submitted: ${item.submissionDate}', style: const TextStyle(fontSize: 12, color: Colors.grey)),
                              ],
                            ),
                            trailing: const Icon(Icons.arrow_forward_ios, size: 16, color: Color(0xFF2A7C13)),
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(builder: (_) => LoanOfficerReviewDetailScreen(appId: item.id)),
                              );
                            },
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
