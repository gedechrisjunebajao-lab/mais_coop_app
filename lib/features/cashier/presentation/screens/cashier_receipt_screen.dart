import 'package:flutter/material.dart';
import '../../../loan_officer/data/loan_application_store.dart';

class CashierReceiptScreen extends StatefulWidget {
  const CashierReceiptScreen({super.key});

  @override
  State<CashierReceiptScreen> createState() => _CashierReceiptScreenState();
}

class _CashierReceiptScreenState extends State<CashierReceiptScreen> {
  String _searchQuery = '';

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

  @override
  Widget build(BuildContext context) {
    final receipts = loanAppStore.receipts.where((r) {
      return _searchQuery.isEmpty ||
          r.receiptId.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          r.memberName.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          r.loanReference.toLowerCase().contains(_searchQuery.toLowerCase());
    }).toList();

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Receipt Management',
              style: TextStyle(
                fontFamily: 'Outfit',
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: Color(0xFF172014),
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'View official MAIS COOP disbursement receipt records. Receipt printing and download are not available from the server yet.',
              style: TextStyle(fontFamily: 'Open Sans', fontSize: 13, color: Color(0xFF4C5549)),
            ),
            const SizedBox(height: 16),
            TextField(
              onChanged: (val) => setState(() => _searchQuery = val),
              decoration: InputDecoration(
                hintText: 'Search by receipt number, member, or reference...',
                prefixIcon: const Icon(Icons.search, color: Color(0xFF70796D)),
                filled: true,
                fillColor: const Color(0xFFEEF1EC),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 16),
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: receipts.isEmpty
                  ? const Center(
                      child: Text('No receipts generated yet. Process a loan release to generate receipts.'),
                    )
                  : ListView.builder(
                      itemCount: receipts.length,
                      itemBuilder: (context, index) {
                        final r = receipts[index];
                        return Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: const Color(0xFFE2E8F0)),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(r.receiptId, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF10B981).withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      r.status,
                                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF10B981)),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(r.memberName, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
                              const SizedBox(height: 4),
                              Text('Loan Ref: ${r.loanReference} • ₱${r.approvedAmount.toStringAsFixed(2)}', style: const TextStyle(color: Color(0xFF007A5E), fontWeight: FontWeight.w600)),
                              const SizedBox(height: 4),
                              Text('Date: ${r.releaseDate} ${r.releaseTime}', style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280))),
                              const SizedBox(height: 12),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.end,
                                children: [
                                  OutlinedButton.icon(
                                    onPressed: () {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'Receipt printing is not available from the server yet.',
                                          ),
                                        ),
                                      );
                                    },
                                    icon: const Icon(Icons.print, size: 16),
                                    label: const Text('Print'),
                                  ),
                                  const SizedBox(width: 8),
                                  ElevatedButton.icon(
                                    onPressed: () {
                                      ScaffoldMessenger.of(context).showSnackBar(
                                        const SnackBar(
                                          content: Text(
                                            'Receipt download is not available from the server yet.',
                                          ),
                                        ),
                                      );
                                    },
                                    icon: const Icon(Icons.download, size: 16),
                                    label: const Text('Download'),
                                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF007A5E), foregroundColor: Colors.white),
                                  ),
                                ],
                              ),
                            ],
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
