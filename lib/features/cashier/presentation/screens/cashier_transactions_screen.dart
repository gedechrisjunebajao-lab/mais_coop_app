import 'package:flutter/material.dart';
import '../../../loan_officer/data/loan_application_store.dart';

class CashierTransactionsScreen extends StatefulWidget {
  const CashierTransactionsScreen({super.key});

  @override
  State<CashierTransactionsScreen> createState() => _CashierTransactionsScreenState();
}

class _CashierTransactionsScreenState extends State<CashierTransactionsScreen> {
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
    final transactions = loanAppStore.transactions.where((t) {
      return _searchQuery.isEmpty ||
          t.transactionId.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          t.memberName.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          t.loanReference.toLowerCase().contains(_searchQuery.toLowerCase());
    }).toList();

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Transaction History',
              style: TextStyle(
                fontFamily: 'Outfit',
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: Color(0xFF172014),
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Complete audit trail of all disbursed loans and cashier transactions.',
              style: TextStyle(fontFamily: 'Open Sans', fontSize: 13, color: Color(0xFF4C5549)),
            ),
            const SizedBox(height: 16),
            TextField(
              onChanged: (val) => setState(() => _searchQuery = val),
              decoration: InputDecoration(
                hintText: 'Search by transaction ID, member name, or reference...',
                prefixIcon: const Icon(Icons.search, color: Color(0xFF70796D)),
                filled: true,
                fillColor: const Color(0xFFEEF1EC),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                contentPadding: const EdgeInsets.symmetric(vertical: 0, horizontal: 16),
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: transactions.isEmpty
                  ? const Center(
                      child: Text('No transactions recorded yet.'),
                    )
                  : ListView.builder(
                      itemCount: transactions.length,
                      itemBuilder: (context, index) {
                        final t = transactions[index];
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
                                  Text(t.transactionId, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15)),
                                  Text('₱${t.amount.toStringAsFixed(2)}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF007A5E))),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(t.memberName, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
                              const SizedBox(height: 4),
                              Text('Loan Ref: ${t.loanReference} • Receipt: ${t.receiptId}', style: const TextStyle(color: Color(0xFF6B7280), fontSize: 13)),
                              const SizedBox(height: 4),
                              Text('Disbursed: ${t.releaseDate} ${t.releaseTime} by ${t.cashierName}', style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280))),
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
