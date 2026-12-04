import 'package:flutter/material.dart';

class LoanOfficerNotificationsScreen extends StatelessWidget {
  final VoidCallback onBack;

  const LoanOfficerNotificationsScreen({super.key, required this.onBack});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Loan Officer Notifications'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: onBack,
        ),
      ),
      body: const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('No database notifications are available.'),
        ),
      ),
    );
  }
}
