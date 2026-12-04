import 'package:flutter/material.dart';

/// Staff profile details are server-authoritative.
///
/// The cooperative API does not expose an employee profile endpoint for the
/// mobile client yet, so this screen must not display fabricated identity or
/// contact details.
class BookkeepingProfileScreen extends StatelessWidget {
  final VoidCallback onBack;

  const BookkeepingProfileScreen({super.key, required this.onBack});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7F4),
      appBar: AppBar(
        title: const Text('Bookkeeping Officer Profile'),
        leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: onBack),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: const [
          Center(
            child: Column(
              children: [
                CircleAvatar(
                  radius: 50,
                  backgroundColor: Color(0xFF2CB580),
                  child: Icon(Icons.person, size: 48, color: Colors.white),
                ),
                SizedBox(height: 12),
                Text(
                  'Bookkeeping Officer',
                  style: TextStyle(
                    fontFamily: 'Outfit',
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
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
