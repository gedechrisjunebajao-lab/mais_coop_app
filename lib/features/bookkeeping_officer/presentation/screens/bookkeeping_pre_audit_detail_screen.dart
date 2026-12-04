import 'package:flutter/material.dart';
import '../../../loan_officer/data/loan_application_store.dart';

class BookkeepingPreAuditDetailScreen extends StatefulWidget {
  final String appId;

  const BookkeepingPreAuditDetailScreen({super.key, required this.appId});

  @override
  State<BookkeepingPreAuditDetailScreen> createState() => _BookkeepingPreAuditDetailScreenState();
}

class _BookkeepingPreAuditDetailScreenState extends State<BookkeepingPreAuditDetailScreen> {
  late TextEditingController _reconciliationRemarksController;
  late TextEditingController _discrepancyController;
  late TextEditingController _verifiedAmountController;

  final List<PreAuditChecklistModel> _checklist = [
    PreAuditChecklistModel('Member Financial Records Match', 'Verify consistency with member savings & equity records.', false),
    PreAuditChecklistModel('Cooperative Equity & Share Capital', 'Check member share capital and equity standing.', false),
    PreAuditChecklistModel('Existing Loan Balance & Obligations', 'Verify current loan balances and outstanding liabilities.', false),
    PreAuditChecklistModel('Supporting Financial Documents', 'Inspect income statements, payslips, and financial proofs.', false),
    PreAuditChecklistModel('Accounting & Calculation Review', 'Validate amortization, interest rate, and financial entries.', false),
  ];

  @override
  void initState() {
    super.initState();
    final app = loanAppStore.applications.firstWhere(
      (a) => a.id == widget.appId,
      orElse: () => loanAppStore.applications.first,
    );
    _reconciliationRemarksController = TextEditingController(text: app.assessment.financialAssessment);
    _discrepancyController = TextEditingController(text: app.assessment.missingRequirements);
    _verifiedAmountController = TextEditingController(text: (app.assessedAmount ?? app.requestedAmount).toStringAsFixed(0));
  }

  @override
  void dispose() {
    _reconciliationRemarksController.dispose();
    _discrepancyController.dispose();
    _verifiedAmountController.dispose();
    super.dispose();
  }

  void _showSnackbar(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  void _startPreAudit(LoanApplicationModel app) {
    app.status = 'Under Review';
    loanAppStore.addReviewHistory(app.id, 'Morgan Patel (Bookkeeping Officer)', 'Start Pre-Audit', 'Financial pre-audit initiated.');
    loanAppStore.updateApplication(app);
    _showSnackbar('Pre-audit started. Status updated to Under Review.');
  }

  void _saveProgress(LoanApplicationModel app) {
    app.assessment.financialAssessment = _reconciliationRemarksController.text;
    app.assessment.missingRequirements = _discrepancyController.text;
    app.assessedAmount = double.tryParse(_verifiedAmountController.text) ?? app.requestedAmount;
    loanAppStore.addReviewHistory(app.id, 'Morgan Patel (Bookkeeping Officer)', 'Save Pre-Audit Progress', 'Financial verification progress saved.');
    loanAppStore.updateApplication(app);
    _showSnackbar('Pre-audit progress saved successfully.');
  }

  void _flagDiscrepancy(LoanApplicationModel app) {
    app.status = 'Discrepancy Found';
    loanAppStore.addReviewHistory(app.id, 'Morgan Patel (Bookkeeping Officer)', 'Flag Discrepancy', _discrepancyController.text);
    loanAppStore.updateApplication(app);
    _showSnackbar('Financial discrepancy flagged and documented.');
  }

  void _requestCorrection(LoanApplicationModel app) {
    app.status = 'Returned';
    loanAppStore.addReviewHistory(app.id, 'Morgan Patel (Bookkeeping Officer)', 'Request Correction', _reconciliationRemarksController.text);
    loanAppStore.updateApplication(app);
    _showSnackbar('Application returned to Loan Officer / Member for correction.');
  }

  void _markVerified(LoanApplicationModel app) {
    app.status = 'Verified';
    loanAppStore.addReviewHistory(app.id, 'Morgan Patel (Bookkeeping Officer)', 'Mark Financial Records Verified', 'All financial checks passed successfully.');
    loanAppStore.updateApplication(app);
    _showSnackbar('Financial records successfully verified.');
  }

  void _completePreAudit(LoanApplicationModel app) {
    app.status = 'Completed';
    loanAppStore.addReviewHistory(app.id, 'Morgan Patel (Bookkeeping Officer)', 'Complete Pre-Audit', 'Pre-audit checklist and financial reconciliation completed.');
    loanAppStore.updateApplication(app);
    _showSnackbar('Pre-audit completed successfully.');
  }

  void _forwardToHeadAdmin(LoanApplicationModel app) {
    app.status = 'Forwarded to Admin';
    app.currentPipelineStep = 3; // Ready for Head Admin final approval
    loanAppStore.addReviewHistory(app.id, 'Morgan Patel (Bookkeeping Officer)', 'Forward to Head Admin', 'Pre-audit passed. Forwarded for final executive approval.');
    loanAppStore.updateApplication(app);
    _showSnackbar('Application successfully forwarded to Head Admin.');
  }

  void _showHistoryModal(LoanApplicationModel app) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => Container(
        padding: const EdgeInsets.all(20),
        height: MediaQuery.of(context).size.height * 0.6,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Audit & Pre-Audit History',
              style: TextStyle(fontFamily: 'Outfit', fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: ListView.builder(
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
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(h.action, style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF2CB580))),
                              Text(h.timestamp, style: const TextStyle(fontSize: 11, color: Colors.grey)),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text('Officer: ${h.officerName}', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
                          const SizedBox(height: 4),
                          Text(h.remarks, style: const TextStyle(fontSize: 13)),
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
    final app = loanAppStore.applications.firstWhere(
      (a) => a.id == widget.appId,
      orElse: () => loanAppStore.applications.first,
    );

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
          // Application & Member Overview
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
                      style: const TextStyle(fontFamily: 'Outfit', fontSize: 18, fontWeight: FontWeight.bold),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFE6F4EA),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        app.status,
                        style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF2CB580), fontSize: 12),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text('Member: ${app.memberName} (${app.membershipNumber})', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                Text('Requested Amount: ₱${app.requestedAmount.toStringAsFixed(2)}', style: const TextStyle(fontSize: 14)),
                Text('Purpose: ${app.loanPurpose}', style: const TextStyle(fontSize: 13, color: Colors.grey)),
                Text('Repayment Period: ${app.repaymentPeriod}', style: const TextStyle(fontSize: 13, color: Colors.grey)),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Financial Reconciliation Section
          const Text('1. Financial Reconciliation & Amount Verification', style: TextStyle(fontFamily: 'Outfit', fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          TextField(
            controller: _verifiedAmountController,
            keyboardType: TextInputType.number,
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
            decoration: const InputDecoration(
              labelText: 'Discrepancy Details / Missing Entries (if any)',
              filled: true,
              fillColor: Colors.white,
            ),
          ),
          const SizedBox(height: 16),

          // Pre-Audit Checklist Section
          const Text('2. Pre-Audit Checklist', style: TextStyle(fontFamily: 'Outfit', fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          ..._checklist.map((item) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: CheckboxListTile(
                  title: Text(item.title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                  subtitle: Text(item.subtitle, style: const TextStyle(fontSize: 12)),
                  value: item.isChecked,
                  activeColor: const Color(0xFF2CB580),
                  onChanged: (val) {
                    setState(() => item.isChecked = val ?? false);
                  },
                ),
              )),
          const SizedBox(height: 16),

          // Supporting Documents Review
          const Text('3. Supporting Financial Documents', style: TextStyle(fontFamily: 'Outfit', fontSize: 16, fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          ...app.documents.map((doc) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text(doc.name, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  subtitle: Text('Status: ${doc.status} • Uploaded: ${doc.uploadDate}', style: const TextStyle(fontSize: 11)),
                  trailing: const Icon(Icons.verified, color: Color(0xFF2CB580), size: 20),
                ),
              )),
          const SizedBox(height: 20),

          // Action Buttons
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                onPressed: () => _startPreAudit(app),
                icon: const Icon(Icons.play_arrow),
                label: const Text('Start Pre-Audit'),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF3B82F6), foregroundColor: Colors.white),
              ),
              ElevatedButton.icon(
                onPressed: () => _saveProgress(app),
                icon: const Icon(Icons.save),
                label: const Text('Save Progress'),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF10B981), foregroundColor: Colors.white),
              ),
              ElevatedButton.icon(
                onPressed: () => _flagDiscrepancy(app),
                icon: const Icon(Icons.warning),
                label: const Text('Flag Discrepancy'),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFF59E0B), foregroundColor: Colors.white),
              ),
              ElevatedButton.icon(
                onPressed: () => _requestCorrection(app),
                icon: const Icon(Icons.reply),
                label: const Text('Request Correction'),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFFEF4444), foregroundColor: Colors.white),
              ),
              ElevatedButton.icon(
                onPressed: () => _markVerified(app),
                icon: const Icon(Icons.check_circle),
                label: const Text('Mark Verified'),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2CB580), foregroundColor: Colors.white),
              ),
              ElevatedButton.icon(
                onPressed: () => _completePreAudit(app),
                icon: const Icon(Icons.task_alt),
                label: const Text('Complete Pre-Audit'),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF172014), foregroundColor: Colors.white),
              ),
              ElevatedButton.icon(
                onPressed: () => _forwardToHeadAdmin(app),
                icon: const Icon(Icons.forward),
                label: const Text('Forward to Head Admin'),
                style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF2A7C13), foregroundColor: Colors.white),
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
