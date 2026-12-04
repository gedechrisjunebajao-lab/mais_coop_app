import 'package:flutter/material.dart';

class AccountingProfileScreen extends StatelessWidget {
  final VoidCallback onBack;

  const AccountingProfileScreen({super.key, required this.onBack});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7F4),
      appBar: AppBar(
        title: const Text('Accounting Officer Profile'),
        leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: onBack),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            const Center(
              child: CircleAvatar(
                radius: 50,
                backgroundColor: Color(0xFF007A5E),
                child: Text('CR', style: TextStyle(fontSize: 32, color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Casey Rivera',
              style: TextStyle(fontFamily: 'Outfit', fontSize: 22, fontWeight: FontWeight.bold),
            ),
            const Text(
              'Senior Accounting Officer • Finance & Audit Department',
              style: TextStyle(fontFamily: 'Open Sans', fontSize: 13, color: Color(0xFF70796D)),
            ),
            const SizedBox(height: 24),
            Card(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    _buildInfoRow(Icons.badge, 'Employee ID', 'EMP-ACC-2026-004'),
                    const Divider(),
                    _buildInfoRow(Icons.email, 'Email Address', 'casey.rivera@maiscoop.org'),
                    const Divider(),
                    _buildInfoRow(Icons.phone, 'Contact Number', '+63 917 555 3829'),
                    const Divider(),
                    _buildInfoRow(Icons.location_on, 'Station', 'Main Cooperative Office - Floor 2'),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(IconData icon, String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Icon(icon, color: const Color(0xFF007A5E), size: 20),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 11, color: Colors.grey)),
                Text(value, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
