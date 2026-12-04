import 'package:flutter/material.dart';

class AccountingOfficerDashboardScreen extends StatelessWidget {
  const AccountingOfficerDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Accounting Officer Dashboard'),
        centerTitle: true,
      ),
      body: Center(
        child: Text(
          'Accounting Officer Dashboard Screen',
          style: theme.textTheme.titleMedium,
        ),
      ),
    );
  }
}
