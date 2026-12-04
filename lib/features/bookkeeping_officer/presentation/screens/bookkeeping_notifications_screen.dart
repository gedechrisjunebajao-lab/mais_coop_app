import 'package:flutter/material.dart';

class BookkeepingNotificationsScreen extends StatelessWidget {
  final VoidCallback onBack;

  const BookkeepingNotificationsScreen({super.key, required this.onBack});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Bookkeeping Notifications'),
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
