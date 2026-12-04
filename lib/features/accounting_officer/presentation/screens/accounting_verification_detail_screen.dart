import 'package:flutter/material.dart';

import '../../../loan_officer/data/loan_application_store.dart';

class AccountingVerificationDetailScreen extends StatefulWidget {
  final String appId;

  const AccountingVerificationDetailScreen({super.key, required this.appId});

  @override
  State<AccountingVerificationDetailScreen> createState() =>
      _AccountingVerificationDetailScreenState();
}

class _AccountingVerificationDetailScreenState
    extends State<AccountingVerificationDetailScreen> {
  late TextEditingController _remarksController;
  late TextEditingController _verifiedAmountController;
  late TextEditingController _transactionRefController;

  @override
  void initState() {
    super.initState();
    final app = loanAppStore.applications.firstWhere(
      (a) => a.id == widget.appId,
      orElse: () => loanAppStore.applications.first,
    );
    _remarksController = TextEditingController(
      text: app.assessment.financialAssessment,
    );
    _verifiedAmountController = TextEditingController(
      text: (app.assessedAmount ?? app.requestedAmount).toStringAsFixed(0),
    );
    _transactionRefController = TextEditingController(
      text: 'TXN-REF-${app.id}-2026',
    );
  }

  @override
  void dispose() {
    _remarksController.dispose();
    _verifiedAmountController.dispose();
    _transactionRefController.dispose();
    super.dispose();
  }

  void _showSnackbar(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  void _saveProgress(LoanApplicationModel app) {
    app.assessment.financialAssessment = _remarksController.text;
    app.assessedAmount =
        double.tryParse(_verifiedAmountController.text) ?? app.requestedAmount;
    loanAppStore.addReviewHistory(
      app.id,
      'Casey Rivera (Accounting Officer)',
      'Save Verification Progress',
      'Accounting remarks and amounts updated.',
    );
    loanAppStore.updateApplication(app);
    _showSnackbar('Verification progress saved.');
  }

  void _verifyPayment(LoanApplicationModel app) {
    app.status = 'Verified';
    app.currentPipelineStep =
        3; // Forwarded to Head Admin or Bookkeeping final check
    loanAppStore.addReviewHistory(
      app.id,
      'Casey Rivera (Accounting Officer)',
      'Verify Payment & Account',
      'Payment reference, payroll deduction, and balances verified successfully.',
    );
    loanAppStore.updateApplication(app);
    _showSnackbar('Payment and accounting record successfully verified.');
    Navigator.pop(context);
  }

  void _returnRecord(LoanApplicationModel app) {
    app.status = 'Returned';
    loanAppStore.addReviewHistory(
      app.id,
      'Casey Rivera (Accounting Officer)',
      'Return for Correction',
      _remarksController.text,
    );
    loanAppStore.updateApplication(app);
    _showSnackbar('Record returned for correction.');
    Navigator.pop(context);
  }

  void _rejectRecord(LoanApplicationModel app) {
    app.status = 'Rejected';
    loanAppStore.addReviewHistory(
      app.id,
      'Casey Rivera (Accounting Officer)',
      'Reject Transaction',
      _remarksController.text,
    );
    loanAppStore.updateApplication(app);
    _showSnackbar('Transaction rejected by Accounting Officer.');
    Navigator.pop(context);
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
              'Verification & Audit History',
              style: TextStyle(
                fontFamily: 'Outfit',
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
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
                              Text(
                                h.action,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF007A5E),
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

    final verifiedAmount =
        double.tryParse(_verifiedAmountController.text) ?? app.requestedAmount;
    final memberRecord = loanAppStore.getMemberRecord(app.memberId);
    final previousBalance =
        memberRecord?.activeLoanBalance ?? app.requestedAmount * 0;
    final newBalance = previousBalance - verifiedAmount;

    return Scaffold(
      appBar: AppBar(
        title: Text('Verify Record: ${app.id}'),
        actions: [
          IconButton(
            icon: const Icon(Icons.history),
            tooltip: 'View History',
            onPressed: () => _showHistoryModal(app),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Status & Info Header
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: const Color(0xFFE6F4EA),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: const Color(0xFF007A5E).withValues(alpha: 0.3),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        app.memberName,
                        style: const TextStyle(
                          fontFamily: 'Outfit',
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF172014),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF007A5E),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          app.status,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Membership Number: ${app.membershipNumber}',
                    style: const TextStyle(
                      fontFamily: 'Open Sans',
                      fontSize: 13,
                    ),
                  ),
                  Text(
                    'Loan Product: ${app.loanProduct}',
                    style: const TextStyle(
                      fontFamily: 'Open Sans',
                      fontSize: 13,
                    ),
                  ),
                  Text(
                    'Submission Date: ${app.submissionDate}',
                    style: const TextStyle(
                      fontFamily: 'Open Sans',
                      fontSize: 13,
                      color: Colors.grey,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Section 1: Payment & Transaction Reference Verification
            const Text(
              'Payment & Reference Verification',
              style: TextStyle(
                fontFamily: 'Outfit',
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _transactionRefController,
              decoration: const InputDecoration(
                labelText: 'Transaction / Payment Reference Number',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.receipt_long),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _verifiedAmountController,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Verified Payment / Loan Amount (₱)',
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.payments_outlined),
              ),
            ),
            const SizedBox(height: 20),

            // Section 2: Balance Calculation & Payroll Deduction Check
            const Text(
              'Financial & Balance Calculation',
              style: TextStyle(
                fontFamily: 'Outfit',
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFD7DED3)),
              ),
              child: Column(
                children: [
                  _buildBalanceRow(
                    'Previous Outstanding Balance:',
                    '₱${previousBalance.toStringAsFixed(2)}',
                  ),
                  const Divider(),
                  _buildBalanceRow(
                    'Verified Payment / Disbursement:',
                    '₱${verifiedAmount.toStringAsFixed(2)}',
                    isGreen: true,
                  ),
                  const Divider(),
                  _buildBalanceRow(
                    'Resulting Balance:',
                    '₱${newBalance < 0 ? 0 : newBalance.toStringAsFixed(2)}',
                    isBold: true,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            // Section 3: Payroll Deduction & Verification Checklist
            const Text(
              'Payroll Deduction & Reference Checklist',
              style: TextStyle(
                fontFamily: 'Outfit',
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              title: const Text('Payroll deduction schedule confirmed'),
              subtitle: const Text(
                'Verified deduction period matches member amortization record.',
              ),
              value: true,
              onChanged: (_) {},
              activeColor: const Color(0xFF007A5E),
            ),
            CheckboxListTile(
              title: const Text('Payment reference consistency verified'),
              subtitle: const Text(
                'No duplicate transaction or reference number detected in register.',
              ),
              value: true,
              onChanged: (_) {},
              activeColor: const Color(0xFF007A5E),
            ),
            const SizedBox(height: 16),

            // Section 4: Verification Remarks
            const Text(
              'Accounting Verification Remarks',
              style: TextStyle(
                fontFamily: 'Outfit',
                fontSize: 16,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _remarksController,
              maxLines: 4,
              decoration: const InputDecoration(
                hintText: 'Enter verification findings, payment discrepancies, or return reasons...',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 24),

            // Action Buttons
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => _saveProgress(app),
                    child: const Text('Save Progress'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF007A5E),
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => _verifyPayment(app),
                    child: const Text('Verify Record'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.orange[800],
                    ),
                    onPressed: () => _returnRecord(app),
                    child: const Text('Return for Correction'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red,
                    ),
                    onPressed: () => _rejectRecord(app),
                    child: const Text('Reject'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBalanceRow(
    String label,
    String value, {
    bool isGreen = false,
    bool isBold = false,
  }) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontFamily: 'Open Sans',
            fontSize: 13,
            fontWeight: isBold ? FontWeight.bold : FontWeight.normal,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontFamily: 'Open Sans',
            fontSize: 14,
            fontWeight: isBold ? FontWeight.bold : FontWeight.w600,
            color: isGreen
                ? const Color(0xFF007A5E)
                : (isBold ? const Color(0xFF172014) : Colors.grey[700]),
          ),
        ),
      ],
    );
  }
}
