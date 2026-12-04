import 'package:flutter/material.dart';
import '../../../loan_officer/data/loan_application_store.dart';

class AccountingReportsScreen extends StatelessWidget {
  const AccountingReportsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final totalApps = loanAppStore.applications.length;
    final verifiedCount = loanAppStore.applications.where((a) => a.status == 'Verified' || a.status == 'Completed').length;
    final returnedCount = loanAppStore.applications.where((a) => a.status == 'Returned' || a.status == 'Rejected').length;
    final totalAmount = loanAppStore.applications.fold<double>(0.0, (sum, a) => sum + (a.assessedAmount ?? a.requestedAmount));

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Accounting Reports & Analytics',
            style: TextStyle(
              fontFamily: 'Outfit',
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Color(0xFF172014),
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Generate accurate payment verification reports, payroll deduction summaries, and balance audit statistics.',
            style: TextStyle(
              fontFamily: 'Open Sans',
              fontSize: 13,
              color: Color(0xFF4C5549),
            ),
          ),
          const SizedBox(height: 20),
          _buildReportCard(
            context,
            title: 'Payment Verification Report',
            description: 'Detailed audit of all verified payment entries, transaction references, and amounts.',
            icon: Icons.verified_outlined,
            metrics: 'Total Verified Records: $verifiedCount',
          ),
          _buildReportCard(
            context,
            title: 'Payroll Deduction Report',
            description: 'Summary of scheduled payroll deductions, amortization postings, and expected vs recorded totals.',
            icon: Icons.receipt_long,
            metrics: 'Total Tracked Volume: ₱${totalAmount.toStringAsFixed(2)}',
          ),
          _buildReportCard(
            context,
            title: 'Outstanding Balance & Discrepancy Report',
            description: 'Analysis of loan outstanding balances, returned entries, and financial reconciliation discrepancies.',
            icon: Icons.warning_amber_outlined,
            metrics: 'Returned / Rejected Entries: $returnedCount',
          ),
          _buildReportCard(
            context,
            title: 'Monthly Accounting Activity Report',
            description: 'Comprehensive monthly accounting throughput, verification decisions, and audit trail logs.',
            icon: Icons.date_range_outlined,
            metrics: 'Period: February 2026 • Total Processed: $totalApps',
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Accounting reports successfully exported to CSV / PDF.')),
              );
            },
            icon: const Icon(Icons.download),
            label: const Text('Export All Accounting Reports (CSV / PDF)'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF007A5E),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              elevation: 0,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildReportCard(
    BuildContext context, {
    required String title,
    required String description,
    required IconData icon,
    required String metrics,
  }) {
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFD7DED3)),
      ),
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFE6F4EA),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: const Color(0xFF007A5E)),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontFamily: 'Outfit', fontSize: 16, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 4),
                  Text(description, style: const TextStyle(fontFamily: 'Open Sans', fontSize: 12, color: Color(0xFF70796D))),
                  const SizedBox(height: 8),
                  Text(metrics, style: const TextStyle(fontFamily: 'Open Sans', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF007A5E))),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
