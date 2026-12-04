import 'package:flutter/material.dart';
import '../../../loan_officer/data/loan_application_store.dart';

class CashierReportsScreen extends StatelessWidget {
  const CashierReportsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final txs = loanAppStore.transactions;
    final totalDisbursed = txs.fold<double>(0.0, (sum, t) => sum + t.amount);
    final totalReleases = txs.length;

    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Cashier Reports & Analytics',
              style: TextStyle(
                fontFamily: 'Outfit',
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: Color(0xFF172014),
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Financial release summaries, transaction totals, and audit metrics.',
              style: TextStyle(fontFamily: 'Open Sans', fontSize: 13, color: Color(0xFF4C5549)),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFECFDF5),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF10B981)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Total Cash Disbursed', style: TextStyle(fontSize: 12, color: Color(0xFF047857))),
                        const SizedBox(height: 8),
                        Text('₱${totalDisbursed.toStringAsFixed(2)}', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF065F46))),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF6FF),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFF3B82F6)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('Total Released Loans', style: TextStyle(fontSize: 12, color: Color(0xFF1D4ED8))),
                        const SizedBox(height: 8),
                        Text('$totalReleases', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF1E3A8A))),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 20),
            const Text('Daily Cash Release Summary', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold)),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                children: [
                  _buildReportRow('Today\'s Disbursed Loans', '$totalReleases'),
                  const Divider(height: 16),
                  _buildReportRow('Today\'s Total Amount', '₱${totalDisbursed.toStringAsFixed(2)}'),
                  const Divider(height: 16),
                  _buildReportRow('Drawer Balance', '₱425,000.00'),
                ],
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton.icon(
              onPressed: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Exporting cashier report summary to CSV/PDF...')),
                );
              },
              icon: const Icon(Icons.download),
              label: const Text('Export Financial Report'),
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF007A5E),
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 48),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReportRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(color: Color(0xFF64748B))),
        Text(value, style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
      ],
    );
  }
}
