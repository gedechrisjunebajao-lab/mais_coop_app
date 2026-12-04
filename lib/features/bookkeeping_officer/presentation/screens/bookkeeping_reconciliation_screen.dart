import 'package:flutter/material.dart';

import '../../../loan_officer/data/loan_application_store.dart';

class BookkeepingReconciliationScreen extends StatefulWidget {
  const BookkeepingReconciliationScreen({super.key});

  @override
  State<BookkeepingReconciliationScreen> createState() =>
      _BookkeepingReconciliationScreenState();
}

class _BookkeepingReconciliationScreenState
    extends State<BookkeepingReconciliationScreen> {
  @override
  void initState() {
    super.initState();
    loanAppStore.addListener(_refresh);
  }

  @override
  void dispose() {
    loanAppStore.removeListener(_refresh);
    super.dispose();
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _returnTransaction(CooperativeFinancialTransaction transaction) {
    final controller = TextEditingController();
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Return Transaction'),
        content: TextField(
          controller: controller,
          maxLines: 3,
          decoration: const InputDecoration(labelText: 'Correction reason'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final saved = loanAppStore.returnFinancialTransaction(
                transactionId: transaction.id,
                reason: controller.text,
              );
              Navigator.pop(dialogContext);
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    saved
                        ? 'Transaction returned for correction.'
                        : 'Return was not allowed.',
                  ),
                ),
              );
            },
            child: const Text('Return'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final transactions = loanAppStore.financialTransactions;
    return Scaffold(
      appBar: AppBar(title: const Text('Transaction Reconciliation')),
      body: transactions.isEmpty
          ? const Center(child: Text('No transactions require reconciliation.'))
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: transactions.length,
              itemBuilder: (context, index) {
                final transaction = transactions[index];
                final isPending = transaction.status == 'Pending';
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          transaction.memberName,
                          style: const TextStyle(
                            fontFamily: 'Outfit',
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        Text('${transaction.id} | ${transaction.reference}'),
                        Text(
                          '${transaction.type}: ₱${transaction.amount.toStringAsFixed(2)}',
                        ),
                        Text('Status: ${transaction.status}'),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton(
                                onPressed: isPending
                                    ? () => _returnTransaction(transaction)
                                    : null,
                                child: const Text('Return'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: FilledButton(
                                onPressed: isPending
                                    ? () {
                                        final posted = loanAppStore
                                            .postFinancialTransaction(
                                              transactionId: transaction.id,
                                              postedBy: 'Morgan Patel',
                                            );
                                        ScaffoldMessenger.of(context)
                                            .showSnackBar(
                                              SnackBar(
                                                content: Text(
                                                  posted
                                                      ? 'Transaction posted and ledger balanced.'
                                                      : 'Transaction could not be posted.',
                                                ),
                                              ),
                                            );
                                      }
                                    : null,
                                child: const Text('Post'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
