import 'package:flutter/material.dart';

/// Transaction reconciliation is a server-authoritative operation.
///
/// The cooperative API does not yet expose a reconciliation queue or a
/// return/post endpoint for the mobile client. Until it does, this screen must
/// not post, return, or balance ledger entries on the device.
class BookkeepingReconciliationScreen extends StatelessWidget {
  const BookkeepingReconciliationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Transaction Reconciliation')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off, size: 48, color: Color(0xFF70796D)),
              const SizedBox(height: 16),
              const Text(
                'Reconciliation is not available from the server yet.',
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                'Posting and returning transactions require a backend '
                'reconciliation endpoint. The mobile client will not mutate '
                'ledger entries on its own.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF70796D), height: 1.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
