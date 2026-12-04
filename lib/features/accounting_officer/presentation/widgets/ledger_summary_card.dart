import 'package:flutter/material.dart';

class LedgerSummaryCard extends StatelessWidget {
  const LedgerSummaryCard({super.key});

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(16.0),
        child: Center(child: Text('Ledger Summary Card')),
      ),
    );
  }
}
