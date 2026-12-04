import 'package:flutter/material.dart';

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
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            const Center(
              child: CircleAvatar(
                radius: 40,
                backgroundColor: Color(0xFF007A5E),
                child: Text('RS', style: TextStyle(fontSize: 24, color: Colors.white, fontWeight: FontWeight.bold)),
              ),
            ),
            const SizedBox(height: 12),
            const Text('Riley Santos', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF1E293B))),
            const SizedBox(height: 4),
            const Text('Cashier Officer • Terminal T-03', style: TextStyle(color: Color(0xFF6B7280), fontSize: 14)),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                children: [
                  _buildProfileRow('Employee ID', 'EMP-2026-089'),
                  const Divider(height: 16),
                  _buildProfileRow('Department', 'Treasury & Cash Operations'),
                  const Divider(height: 16),
                  _buildProfileRow('Email', 'riley.santos@maiscoop.org'),
                  const Divider(height: 16),
                  _buildProfileRow('Contact Number', '+63 917 555 0192'),
                  const Divider(height: 16),
                  _buildProfileRow('Account Status', 'Active'),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProfileRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(color: Color(0xFF64748B))),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF1E293B))),
      ],
    );
  }
}
