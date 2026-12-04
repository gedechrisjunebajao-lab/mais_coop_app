import 'package:flutter/material.dart';

import '../../../../core/presentation/widgets/logout_button.dart';

class BookkeepingOfficerDashboardScreen extends StatelessWidget {
  const BookkeepingOfficerDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Bookkeeping Officer Dashboard'),
        centerTitle: true,
        actions: const [LogoutButton()],
      ),
      body: Center(
        child: Text(
          'Bookkeeping Officer Dashboard Screen',
          style: theme.textTheme.titleMedium,
        ),
      ),
    );
  }
}
