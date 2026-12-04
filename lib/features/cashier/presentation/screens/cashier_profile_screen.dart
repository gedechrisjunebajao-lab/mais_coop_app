import 'package:flutter/material.dart';

/// Staff profile details are server-authoritative.
///
/// The cooperative API does not expose an employee profile endpoint for the
/// mobile client yet, so this screen must not display fabricated identity or
/// contact details.
class CashierProfileScreen extends StatelessWidget {
  final VoidCallback? onBack;

  const CashierProfileScreen({super.key, this.onBack});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Cashier Profile'),
        backgroundColor: const Color(0xFF007A5E),
        foregroundColor: Colors.white,
        leading: onBack != null
            ? IconButton(icon: const Icon(Icons.arrow_back), onPressed: onBack)
            : null,
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: const [
          Center(
            child: Column(
              children: [
                CircleAvatar(
                  radius: 40,
                  backgroundColor: Color(0xFF007A5E),
                  child: Icon(Icons.person, size: 40, color: Colors.white),
                ),
                SizedBox(height: 12),
                Text(
                  'Cashier',
                  style: TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF1E293B),
                  ),
                ),
              ],
            ),
          ),
          SizedBox(height: 24),
          Card(
            child: ListTile(
              leading: Icon(Icons.cloud_off),
              title: Text('Profile details are not available from the server yet.'),
              subtitle: Text(
                'Employee ID, department, email, and contact details must come '
                'from the cooperative server. They are not stored on the device.',
              ),
            ),
          ),
        ],
      ),
    );
  }
}
