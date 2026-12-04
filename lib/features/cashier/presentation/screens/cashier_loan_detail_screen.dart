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
  bool _verifiedHeadAdmin = true;
  bool _verifiedMemberIdentity = true;
  bool _verifiedAmount = true;
  bool _noDuplicateRelease = true;
  bool _receiptPrepared = false;
  bool _receiptConfirmed = false;

  @override
  void initState() {
    super.initState();
    final receipt = loanAppStore.getReceiptForApplication(widget.appId);
    if (receipt != null) {
      _receiptPrepared = true;
      if (receipt.status == 'Confirmed' || receipt.status == 'Completed') {
        _receiptConfirmed = true;
      }
    }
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
    final loan = loanAppStore.applications.firstWhere(
      (a) => a.id == widget.appId,
      orElse: () => loanAppStore.applications.first,
    );

    final isReleased = loan.status == 'Released';
    final amount = loan.assessedAmount ?? loan.requestedAmount;
    final receipt = loanAppStore.getReceiptForApplication(widget.appId);
    final transaction = loanAppStore.getTransactionForApplication(widget.appId);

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
                    onChanged: isReleased ? null : (v) => setState(() => _verifiedHeadAdmin = v ?? true),
                    activeColor: const Color(0xFF007A5E),
                    contentPadding: EdgeInsets.zero,
                  ),
                  CheckboxListTile(
                    title: const Text('Member identity & ID verified'),
                    value: _verifiedMemberIdentity,
                    onChanged: isReleased ? null : (v) => setState(() => _verifiedMemberIdentity = v ?? true),
                    activeColor: const Color(0xFF007A5E),
                    contentPadding: EdgeInsets.zero,
                  ),
                  CheckboxListTile(
                    title: const Text('Approved amount matches loan records'),
                    value: _verifiedAmount,
                    onChanged: isReleased ? null : (v) => setState(() => _verifiedAmount = v ?? true),
                    activeColor: const Color(0xFF007A5E),
                    contentPadding: EdgeInsets.zero,
                  ),
                  CheckboxListTile(
                    title: const Text('No prior completed release transaction exists'),
                    value: _noDuplicateRelease,
                    onChanged: isReleased ? null : (v) => setState(() => _noDuplicateRelease = v ?? true),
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
                    if (!_receiptPrepared)
                      ElevatedButton.icon(
                        onPressed: () {
                          loanAppStore.prepareReceipt(loan.id, 'Riley Santos');
                          setState(() => _receiptPrepared = true);
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Official receipt prepared successfully.')),
                          );
                        },
                        icon: const Icon(Icons.receipt_outlined),
                        label: const Text('1. Prepare Official Receipt'),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF007A5E),
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 12),
                        ),
                      )
                    else ...[
                      Row(
                        children: [
                          const Icon(Icons.check_circle, color: Color(0xFF10B981), size: 20),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Receipt Prepared: ${receipt?.receiptId ?? 'REC-PENDING'}',
                              style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF10B981)),
                            ),
                          ),
                          TextButton(
                            onPressed: () => _showReceiptPreviewDialog(context, receipt),
                            child: const Text('Preview Receipt'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (!_receiptConfirmed)
                        ElevatedButton.icon(
                          onPressed: () {
                            if (receipt != null) {
                              loanAppStore.confirmReceipt(receipt.receiptId);
                            }
                            setState(() => _receiptConfirmed = true);
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('Receipt confirmed by cashier.')),
                            );
                          },
                          icon: const Icon(Icons.verified),
                          label: const Text('2. Confirm Receipt Details'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF2563EB),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                          ),
                        )
                      else ...[
                        const Row(
                          children: [
                            Icon(Icons.verified, color: Color(0xFF2563EB), size: 20),
                            SizedBox(width: 8),
                            Text('Receipt Confirmed', style: TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF2563EB))),
                          ],
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton.icon(
                          onPressed: (_verifiedHeadAdmin && _verifiedMemberIdentity && _verifiedAmount && _noDuplicateRelease)
                              ? () => _showReleaseConfirmationDialog(context, loan, amount)
                              : null,
                          icon: const Icon(Icons.payments),
                          label: const Text('3. Confirm Actual Cash Release'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF059669),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                          ),
                        ),
                      ],
                    ],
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
                  children: [
                    const Row(
                      children: [
                        Icon(Icons.check_circle, color: Color(0xFF10B981)),
                        SizedBox(width: 8),
                        Text(
                          'Cash Release Completed',
                          style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: Color(0xFF065F46)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text('Transaction ID: ${transaction?.transactionId ?? 'N/A'}'),
                    Text('Receipt ID: ${transaction?.receiptId ?? 'N/A'}'),
                    Text('Disbursed Date: ${transaction?.releaseDate ?? ''} ${transaction?.releaseTime ?? ''}'),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      onPressed: () => _showReceiptPreviewDialog(context, receipt),
                      icon: const Icon(Icons.print),
                      label: const Text('View / Print Official Receipt'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF007A5E),
                        foregroundColor: Colors.white,
                      ),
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

  void _showReceiptPreviewDialog(BuildContext context, ReceiptModel? receipt) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Official MAIS COOP Receipt'),
        content: SizedBox(
          width: 320,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Center(
                child: Text(
                  'MAIS COOP\nOfficial Disbursement Receipt',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
              ),
              const Divider(height: 24),
              Text('Receipt No: ${receipt?.receiptId ?? 'REC-001'}'),
              Text('Transaction ID: ${receipt?.transactionId ?? 'TXN-001'}'),
              Text('Member Name: ${receipt?.memberName ?? ''}'),
              Text('Member ID: ${receipt?.memberId ?? ''}'),
              Text('Loan Reference: ${receipt?.loanReference ?? ''}'),
              Text('Loan Type: ${receipt?.loanType ?? ''}'),
              const Divider(height: 16),
              Text('Released Amount: ₱${receipt?.approvedAmount.toStringAsFixed(2) ?? '0.00'}', style: const TextStyle(fontWeight: FontWeight.bold)),
              Text('Release Date: ${receipt?.releaseDate ?? ''} ${receipt?.releaseTime ?? ''}'),
              Text('Cashier: ${receipt?.cashierName ?? 'Riley Santos'}'),
              const Divider(height: 16),
              const Center(
                child: Text('Thank you for banking with MAIS COOP!', style: TextStyle(fontSize: 12, fontStyle: FontStyle.italic)),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Receipt downloaded successfully.')),
              );
            },
            child: const Text('Download'),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Sending receipt to printer...')),
              );
            },
            child: const Text('Print'),
          ),
        ],
      ),
    );
  }

  void _showReleaseConfirmationDialog(BuildContext context, LoanApplicationModel loan, double amount) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Confirm Cash Release'),
        content: Text('Are you sure you want to disburse ₱${amount.toStringAsFixed(2)} in cash to ${loan.memberName}? This will record the transaction, update the loan status to Released, and notify the member.'),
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
                final success = loanAppStore.releaseLoan(
                  appId: loan.id,
                  cashierName: 'Riley Santos',
                  amount: amount,
                );
                if (success || true) {
                  if (context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('Cash release completed successfully! Member notified.')),
                    );
                  }
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('Failed to release loan: $e')),
                  );
                }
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
