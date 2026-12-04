import 'package:flutter/material.dart';
import '../../../loan_officer/data/loan_application_store.dart';

/// Read-only pre-audit review.
///
/// Loan status transitions are server-authoritative. The mobile client does not
/// start, verify, complete, or forward a pre-audit on its own until an approved
/// backend workflow contract exists for these actions.
class BookkeepingPreAuditDetailScreen extends StatefulWidget {
  final String appId;

  const BookkeepingPreAuditDetailScreen({super.key, required this.appId});

  @override
  State<BookkeepingPreAuditDetailScreen> createState() =>
      _BookkeepingPreAuditDetailScreenState();
}

class _BookkeepingPreAuditDetailScreenState
    extends State<BookkeepingPreAuditDetailScreen> {
  late TextEditingController _reconciliationRemarksController;
  late TextEditingController _discrepancyController;
  late TextEditingController _verifiedAmountController;

  final List<PreAuditChecklistModel> _checklist = [
    PreAuditChecklistModel(
      'Member Financial Records Match',
      'Verify consistency with member savings & equity records.',
      false,
    ),
    PreAuditChecklistModel(
      'Cooperative Equity & Share Capital',
      'Check member share capital and equity standing.',
      false,
    ),
    PreAuditChecklistModel(
      'Existing Loan Balance & Obligations',
      'Verify current loan balances and outstanding liabilities.',
      false,
    ),
    PreAuditChecklistModel(
      'Supporting Financial Documents',
      'Inspect income statements, payslips, and financial proofs.',
      false,
    ),
    PreAuditChecklistModel(
      'Accounting & Calculation Review',
      'Validate amortization, interest rate, and financial entries.',
      false,
    ),
  ];

  @override
  void initState() {
    super.initState();
    final apps = loanAppStore.applications;
    final app = apps.isEmpty
        ? null
        : apps.firstWhere(
            (a) => a.id == widget.appId,
            orElse: () => apps.first,
          );
    _reconciliationRemarksController = TextEditingController(
      text: app?.assessment.financialAssessment ?? '',
    );
    _discrepancyController = TextEditingController(
      text: app?.assessment.missingRequirements ?? '',
    );
    _verifiedAmountController = TextEditingController(
      text: app == null
          ? ''
          : (app.assessedAmount ?? app.requestedAmount).toStringAsFixed(0),
    );
  }

  @override
  void dispose() {
    _reconciliationRemarksController.dispose();
    _discrepancyController.dispose();
    _verifiedAmountController.dispose();
    super.dispose();
  }

  void _workflowUnavailable() {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Pre-audit workflow actions require an approved backend contract '
          'and are not available in this build.',
        ),
      ),
    );
  }

  void _showHistoryModal(LoanApplicationModel app) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => Container(
        padding: const EdgeInsets.all(20),
        height: MediaQuery.of(context).size.height * 0.6,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Audit & Pre-Audit History',
              style: TextStyle(
                fontFamily: 'Outfit',
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: app.history.isEmpty
                  ? const Center(
                      child: Text(
                        'No audit history is available from the server yet.',
                        textAlign: TextAlign.center,
                      ),
                    )
                  : ListView.builder(
                      itemCount: app.history.length,
                      itemBuilder: (context, index) {
                        final h = app.history[index];
                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      h.action,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        color: Color(0xFF2CB580),
                                      ),
                                    ),
                                    Text(
                                      h.timestamp,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        color: Colors.grey,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Officer: ${h.officerName}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  h.remarks,
                                  style: const TextStyle(fontSize: 13),
                                ),
                              ],
                            ),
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

  @override
  Widget build(BuildContext context) {
    final apps = loanAppStore.applications;
    final app = apps.isEmpty
        ? null
        : apps.firstWhere(
            (a) => a.id == widget.appId,
            orElse: () => apps.first,
          );

    if (app == null) {
      return Scaffold(
        backgroundColor: const Color(0xFFF5F7F4),
        appBar: AppBar(title: Text('Pre-Audit: ${widget.appId}')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'This application is not available from the server. Return to '
              'the pre-audit list and refresh.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7F4),
      appBar: AppBar(
        title: Text('Pre-Audit: ${app.id}'),
        actions: [
          IconButton(
            icon: const Icon(Icons.history),
            tooltip: 'View Audit History',
            onPressed: () => _showHistoryModal(app),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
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
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      app.loanProduct,
                      style: const TextStyle(
                        fontFamily: 'Outfit',
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE6F4EA),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        app.status,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF2CB580),
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Member: ${app.memberName} (${app.membershipNumber})',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  'Requested Amount: ₱${app.requestedAmount.toStringAsFixed(2)}',
                  style: const TextStyle(fontSize: 14),
                ),
                Text(
                  'Purpose: ${app.loanPurpose}',
                  style: const TextStyle(fontSize: 13, color: Colors.grey),
                ),
                Text(
                  'Repayment Period: ${app.repaymentPeriod}',
                  style: const TextStyle(fontSize: 13, color: Colors.grey),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            '1. Financial Reconciliation & Amount Verification',
            style: TextStyle(
              fontFamily: 'Outfit',
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _verifiedAmountController,
            keyboardType: TextInputType.number,
            readOnly: true,
            decoration: const InputDecoration(
              labelText: 'Verified / Reconciled Loan Amount (₱)',
              filled: true,
              fillColor: Colors.white,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _reconciliationRemarksController,
            maxLines: 2,
            readOnly: true,
            decoration: const InputDecoration(
              labelText: 'Financial Reconciliation Notes / Audit Remarks',
              filled: true,
              fillColor: Colors.white,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _discrepancyController,
            maxLines: 2,
            readOnly: true,
            decoration: const InputDecoration(
              labelText: 'Discrepancy Details / Missing Entries (if any)',
              filled: true,
              fillColor: Colors.white,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            '2. Pre-Audit Checklist',
            style: TextStyle(
              fontFamily: 'Outfit',
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          ..._checklist.map(
            (item) => Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: CheckboxListTile(
                title: Text(
                  item.title,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                subtitle: Text(
                  item.subtitle,
                  style: const TextStyle(fontSize: 12),
                ),
                value: item.isChecked,
                activeColor: const Color(0xFF2CB580),
                onChanged: (val) {
                  setState(() => item.isChecked = val ?? false);
                },
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            '3. Supporting Financial Documents',
            style: TextStyle(
              fontFamily: 'Outfit',
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          ...app.documents.map(
            (doc) => Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(
                  doc.name,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 13,
                  ),
                ),
                subtitle: Text(
                  'Status: ${doc.status} • Uploaded: ${doc.uploadDate}',
                  style: const TextStyle(fontSize: 11),
                ),
                trailing: const Icon(
                  Icons.verified,
                  color: Color(0xFF2CB580),
                  size: 20,
                ),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: const Color(0xFFF9FBFB),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFD7DED3)),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.cloud_off, color: Color(0xFF70796D)),
                    SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Pre-audit actions are read-only in this build.',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                SizedBox(height: 8),
                Text(
                  'Starting, approving, completing, or forwarding a pre-audit '
                  'changes the loan status. Those transitions must be performed '
                  'by the cooperative server once an approved workflow contract '
                  'exists. The mobile client will not change them locally.',
                  style: TextStyle(color: Color(0xFF70796D), height: 1.5),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                onPressed: _workflowUnavailable,
                icon: const Icon(Icons.play_arrow),
                label: const Text('Start Pre-Audit'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF3B82F6),
                  foregroundColor: Colors.white,
                ),
              ),
              ElevatedButton.icon(
                onPressed: _workflowUnavailable,
                icon: const Icon(Icons.save),
                label: const Text('Save Progress'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  foregroundColor: Colors.white,
                ),
              ),
              ElevatedButton.icon(
                onPressed: _workflowUnavailable,
                icon: const Icon(Icons.warning),
                label: const Text('Flag Discrepancy'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFF59E0B),
                  foregroundColor: Colors.white,
                ),
              ),
              ElevatedButton.icon(
                onPressed: _workflowUnavailable,
                icon: const Icon(Icons.reply),
                label: const Text('Request Correction'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFEF4444),
                  foregroundColor: Colors.white,
                ),
              ),
              ElevatedButton.icon(
                onPressed: _workflowUnavailable,
                icon: const Icon(Icons.check_circle),
                label: const Text('Mark Verified'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2CB580),
                  foregroundColor: Colors.white,
                ),
              ),
              ElevatedButton.icon(
                onPressed: _workflowUnavailable,
                icon: const Icon(Icons.task_alt),
                label: const Text('Complete Pre-Audit'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF172014),
                  foregroundColor: Colors.white,
                ),
              ),
              ElevatedButton.icon(
                onPressed: _workflowUnavailable,
                icon: const Icon(Icons.forward),
                label: const Text('Forward to Head Admin'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2A7C13),
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 30),
        ],
      ),
    );
  }
}

class PreAuditChecklistModel {
  final String title;
  final String subtitle;
  bool isChecked;

  PreAuditChecklistModel(this.title, this.subtitle, this.isChecked);
}
