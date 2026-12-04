import 'package:flutter/material.dart';

class EmployeeActionCard extends StatelessWidget {
  const EmployeeActionCard({super.key});

  @override
  Widget build(BuildContext context) {
    return const Card(
      child: Padding(
        padding: EdgeInsets.all(16.0),
        child: Center(
          child: Text('Employee Action Card'),
        ),
      ),
    );
  }
}
