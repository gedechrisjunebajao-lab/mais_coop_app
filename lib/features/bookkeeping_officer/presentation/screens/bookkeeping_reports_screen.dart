import 'package:flutter/material.dart';
import '../../../loan_officer/data/loan_application_store.dart';

class BookkeepingReportsScreen extends StatelessWidget {
  const BookkeepingReportsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final totalApps = loanAppStore.applications.length;
    final verifiedCount = loanAppStore.applications.where((a) => a.status == 'Verified' || a.status == 'Completed' || a.status == 'Forwarded to Admin').length;
    final discrepanciesCount = loanAppStore.applications.where((a) => a.status == 'Discrepancy Found' || a.status == 'Returned').length;
    final totalReviewedAmount = loanAppStore.applications.fold<double>(0.0, (sum, a) => sum + (a.assessedAmount ?? a.requestedAmount));

    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'Bookkeeping Reports & Analytics',
            style: TextStyle(
              fontFamily: 'Outfit',
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Color(0xFF172014),
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Generate pre-audit summary reports, financial verification audits, and reconciliation statistics.',
            style: TextStyle(
              fontFamily: 'Open Sans',
              fontSize: 13,
              color: Color(0xFF4C5549),
            ),
          ),
          const SizedBox(height: 20),
          _buildReportCard(
            context,
            title: 'Pre-Audit Summary Report',
            description: 'Comprehensive summary of all pre-audited loan applications, statuses, and recommendations.',
            icon: Icons.summarize_outlined,
            metrics: 'Total Applications: $totalApps • Verified: $verifiedCount',
          ),
          _buildReportCard(
            context,
            title: 'Financial Verification & Reconciliation',
            description: 'Audit report on supporting financial document consistency and amount reconciliations.',
            icon: Icons.account_balance_wallet_outlined,
            metrics: 'Total Reviewed Amount: ₱${totalReviewedAmount.toStringAsFixed(2)}',
          ),
          _buildReportCard(
            context,
            title: 'Discrepancy & Returned Applications Report',
            description: 'Detailed logs of flagged financial discrepancies, missing entries, and correction requests.',
            icon: Icons.warning_amber_outlined,
            metrics: 'Discrepancies / Returned: $discrepanciesCount',
          ),
          _buildReportCard(
            context,
            title: 'Monthly Bookkeeping Activity Report',
            description: 'Monthly ledger postings, pre-audit throughput, and executive handoffs to Head Admin.',
            icon: Icons.date_range_outlined,
            metrics: 'Active Period: February 2026',
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Bookkeeping reports successfully exported to CSV / PDF.')),
              );
            },
            icon: const Icon(Icons.download),
            label: const Text('Export All Reports (CSV / PDF)'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF2CB580),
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
              child: Icon(icon, color: const Color(0xFF2CB580)),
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
                  Text(metrics, style: const TextStyle(fontFamily: 'Open Sans', fontSize: 12, fontWeight: FontWeight.bold, color: Color(0xFF2CB580))),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
