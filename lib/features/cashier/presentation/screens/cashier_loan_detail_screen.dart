import 'package:flutter/material.dart';
import '../../../../app/dependency_injection.dart';
import '../../domain/repositories/cashier_repository.dart';
import '../../../loan_officer/data/loan_application_store.dart';

class CashierLoanDetailScreen extends StatefulWidget {
  final String appId;

  const CashierLoanDetailScreen({super.key, required this.appId});

  @override
  State<CashierLoanDetailScreen> createState() => _CashierLoanDetailScreenState();
}

class _CashierLoanDetailScreenState extends State<CashierLoanDetailScreen> {
  bool _verifiedHeadAdmin = false;
  bool _verifiedMemberIdentity = false;
  bool _verifiedAmount = false;
  bool _noDuplicateRelease = false;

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
    final matches = loanAppStore.applications.where((a) => a.id == widget.appId);
    if (matches.isEmpty) {
      return Scaffold(
        backgroundColor: const Color(0xFFF8FAFC),
        appBar: AppBar(
          title: Text('Loan Release: ${widget.appId}'),
          backgroundColor: const Color(0xFF007A5E),
          foregroundColor: Colors.white,
        ),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'This loan is not available from the server. Return to the release list and refresh.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }
    final loan = matches.first;

    final isReleased = loan.status == 'Released';
    final amount = loan.assessedAmount ?? loan.requestedAmount;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text('Loan Release: ${loan.id}'),
        backgroundColor: const Color(0xFF007A5E),
        foregroundColor: Colors.white,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Status Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Current Status', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                      const SizedBox(height: 4),
                      Text(
                        loan.status,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: isReleased ? const Color(0xFF10B981) : const Color(0xFFF59E0B),
                        ),
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      const Text('Approved Amount', style: TextStyle(fontSize: 12, color: Color(0xFF64748B))),
                      const SizedBox(height: 4),
                      Text(
                        '₱${amount.toStringAsFixed(2)}',
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF007A5E),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Member Information
            const Text('Member Information', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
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
                  _buildInfoRow('Full Name', loan.memberName),
                  const Divider(height: 16),
                  _buildInfoRow('Member ID', loan.memberId),
                  const Divider(height: 16),
                  _buildInfoRow('Membership No.', loan.membershipNumber),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Loan Information
            const Text('Loan Information', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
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
                  _buildInfoRow('Application ID', loan.id),
                  const Divider(height: 16),
                  _buildInfoRow('Loan Type', loan.loanProduct),
                  const Divider(height: 16),
                  _buildInfoRow('Loan Purpose', loan.loanPurpose),
                  const Divider(height: 16),
                  _buildInfoRow('Repayment Period', loan.repaymentPeriod),
                  const Divider(height: 16),
                  _buildInfoRow('Submission Date', loan.submissionDate),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Verification Checklist
            const Text('Cashier Verification Checklist', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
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
                  CheckboxListTile(
                    title: const Text('Loan has final Head Admin approval'),
                    value: _verifiedHeadAdmin,
                    onChanged: isReleased ? null : (v) => setState(() => _verifiedHeadAdmin = v ?? false),
                    activeColor: const Color(0xFF007A5E),
                    contentPadding: EdgeInsets.zero,
                  ),
                  CheckboxListTile(
                    title: const Text('Member identity & ID verified'),
                    value: _verifiedMemberIdentity,
                    onChanged: isReleased ? null : (v) => setState(() => _verifiedMemberIdentity = v ?? false),
                    activeColor: const Color(0xFF007A5E),
                    contentPadding: EdgeInsets.zero,
                  ),
                  CheckboxListTile(
                    title: const Text('Approved amount matches loan records'),
                    value: _verifiedAmount,
                    onChanged: isReleased ? null : (v) => setState(() => _verifiedAmount = v ?? false),
                    activeColor: const Color(0xFF007A5E),
                    contentPadding: EdgeInsets.zero,
                  ),
                  CheckboxListTile(
                    title: const Text('No prior completed release transaction exists'),
                    value: _noDuplicateRelease,
                    onChanged: isReleased ? null : (v) => setState(() => _noDuplicateRelease = v ?? false),
                    activeColor: const Color(0xFF007A5E),
                    contentPadding: EdgeInsets.zero,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Receipt & Release Actions
            if (!isReleased) ...[
              const Text('Receipt & Release Action', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFE2E8F0)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const Text(
                      'Official receipt preparation, printing, and download are not available from the server yet. '
                      'Verify the checklist above, then confirm the release. The cooperative server records the disbursement.',
                      style: TextStyle(fontSize: 13, color: Color(0xFF64748B), height: 1.5),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton.icon(
                      onPressed: (_verifiedHeadAdmin && _verifiedMemberIdentity && _verifiedAmount && _noDuplicateRelease)
                          ? () => _showReleaseConfirmationDialog(context, loan, amount)
                          : null,
                      icon: const Icon(Icons.payments),
                      label: const Text('Confirm Actual Cash Release'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                    ),
                  ],
                ),
              ),
            ] else ...[
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFECFDF5),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF10B981)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: const [
                    Row(
                      children: [
                        Icon(Icons.check_circle, color: Color(0xFF10B981)),
                        SizedBox(width: 8),
                        Text(
                          'Loan marked as released',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF065F46)),
                        ),
                      ],
                    ),
                    SizedBox(height: 8),
                    Text(
                      'The cooperative server reports this loan as released. '
                      'Receipt printing and download are not available yet.',
                      style: TextStyle(color: Color(0xFF065F46), height: 1.5),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(color: Color(0xFF64748B), fontSize: 14)),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF1E293B), fontSize: 14)),
      ],
    );
  }

  void _showReleaseConfirmationDialog(BuildContext context, LoanApplicationModel loan, double amount) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm Cash Release'),
        content: Text('Are you sure you want to disburse ₱${amount.toStringAsFixed(2)} in cash to ${loan.memberName}? The cooperative server records the transaction and notifies the member.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await sl<CashierRepository>().releaseLoan(
                  loanId: loan.id,
                  releasedAmount: amount,
                );
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Release recorded by the cooperative server.')),
                );
                Navigator.of(context).pop();
              } catch (e) {
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Could not record the release: $e')),
                );
              }
            },
            style: ElevatedButton.styleFrom(backgroundColor: const Color(0xFF059669), foregroundColor: Colors.white),
            child: const Text('Confirm Release'),
          ),
        ],
      ),
    );
  }
}
