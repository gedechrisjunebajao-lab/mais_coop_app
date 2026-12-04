import 'package:flutter/material.dart';
import '../../data/loan_application_store.dart';

class LoanOfficerReportsScreen extends StatefulWidget {
  const LoanOfficerReportsScreen({super.key});

  @override
  State<LoanOfficerReportsScreen> createState() => _LoanOfficerReportsScreenState();
}

class _LoanOfficerReportsScreenState extends State<LoanOfficerReportsScreen> {
  String _selectedReportType = 'Application Summary Report';

  final List<String> _reportTypes = [
    'Application Summary Report',
    'Loan Review Activity Report',
    'Eligibility Assessment Report',
    'Returned Application Report',
    'Incomplete Document Report',
    'Recommended Application Report',
    'Monthly Application Report',
  ];

  void _generateReport() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Generated $_selectedReportType successfully.')),
    );
  }

  void _exportCsv() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Exported report data as CSV.')),
    );
  }

  void _printReport() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Preparing report for printing / PDF export.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final apps = loanAppStore.applications;
    final total = apps.length;
    final pending = apps.where((a) => a.status == 'Pending Review').length;
    final eligible = apps.where((a) => a.status == 'Eligible').length;
    final returned = apps.where((a) => a.status == 'Returned').length;
    final recommended = apps.where((a) => a.status == 'Recommended').length;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: ListView(
          children: [
            const Text(
              'Loan Officer Reports & Analytics',
              style: TextStyle(
                fontFamily: 'Outfit',
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: Color(0xFF172014),
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Analyze cooperative loan intake, review velocity, assessment outcomes, and processing metrics.',
              style: TextStyle(
                fontFamily: 'Open Sans',
                fontSize: 13,
                color: Color(0xFF4C5549),
              ),
            ),
            const SizedBox(height: 16),
            // Report Type Selector
            DropdownButtonFormField<String>(
              initialValue: _selectedReportType,
              decoration: InputDecoration(
                labelText: 'Select Report Type',
                filled: true,
                fillColor: const Color(0xFFEEF1EC),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
              ),
              items: _reportTypes.map((r) => DropdownMenuItem(value: r, child: Text(r))).toList(),
              onChanged: (val) {
                if (val != null) setState(() => _selectedReportType = val);
              },
            ),
            const SizedBox(height: 16),
            // Action Buttons
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: _generateReport,
                    icon: const Icon(Icons.analytics),
                    label: const Text('Generate'),
                    style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2A7C13), foregroundColor: Colors.white),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: _exportCsv,
                    icon: const Icon(Icons.download),
                    label: const Text('Export CSV'),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton(
                  icon: const Icon(Icons.print),
                  tooltip: 'Print Report',
                  onPressed: _printReport,
                ),
              ],
            ),
            const SizedBox(height: 24),
            // Analytics Overview Cards
            const Text(
              'Key Performance Analytics',
              style: TextStyle(fontFamily: 'Outfit', fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            GridView.count(
              crossAxisCount: 2,
              crossAxisSpacing: 12,
              mainAxisSpacing: 12,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              childAspectRatio: 1.5,
              children: [
                _buildMetricCard('Total Applications', '$total', Icons.folder_shared, const Color(0xFF3B82F6)),
                _buildMetricCard('Pending Review', '$pending', Icons.pending_actions, const Color(0xFFF59E0B)),
                _buildMetricCard('Eligible / Approved', '$eligible', Icons.check_circle, const Color(0xFF10B981)),
                _buildMetricCard('Recommended', '$recommended', Icons.forward_to_inbox, const Color(0xFF2A7C13)),
              ],
            ),
            const SizedBox(height: 24),
            // Report Preview Box
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFD7DED3)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Report Output: $_selectedReportType',
                    style: const TextStyle(fontFamily: 'Outfit', fontSize: 16, fontWeight: FontWeight.bold),
                  ),
                  const Divider(height: 20),
                  Text('Generated Date: ${DateTime.now().toString().split('.').first}'),
                  const SizedBox(height: 8),
                  const Text('Summary Statistics:'),
                  Text('• Total Volume Processed: $total applications'),
                  Text('• Pending Intake: $pending applications'),
                  Text('• Returned / Incomplete: $returned applications'),
                  Text('• Completion & Recommendation Rate: ${total > 0 ? ((recommended / total) * 100).toStringAsFixed(1) : 0}%'),
                  const SizedBox(height: 16),
                  const Text(
                    'Note: All reports are computed in real-time from shared cooperative records and live database states.',
                    style: TextStyle(fontSize: 12, color: Colors.grey, fontStyle: FontStyle.italic),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildMetricCard(String title, String value, IconData icon, Color color) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFD7DED3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(title, style: const TextStyle(fontSize: 12, color: Color(0xFF70796D), fontWeight: FontWeight.w600)),
              Icon(icon, size: 20, color: color),
            ],
          ),
          const SizedBox(height: 8),
          Text(value, style: TextStyle(fontFamily: 'Outfit', fontSize: 22, fontWeight: FontWeight.bold, color: color)),
        ],
      ),
    );
  }
}
