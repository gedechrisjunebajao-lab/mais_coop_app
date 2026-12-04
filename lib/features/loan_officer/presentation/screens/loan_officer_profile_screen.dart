import 'package:flutter/material.dart';

class LoanOfficerProfileScreen extends StatelessWidget {
  final VoidCallback onBack;

  const LoanOfficerProfileScreen({super.key, required this.onBack});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF5F7F4),
      appBar: AppBar(
        title: const Text('Loan Officer Profile'),
        leading: IconButton(icon: const Icon(Icons.arrow_back), onPressed: onBack),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Center(
            child: Column(
              children: [
                const CircleAvatar(
                  radius: 50,
                  backgroundColor: Color(0xFF2A7C13),
                  child: Text('JL', style: TextStyle(fontSize: 32, color: Colors.white, fontWeight: FontWeight.bold)),
                ),
                const SizedBox(height: 12),
                const Text('Jordan Lee', style: TextStyle(fontFamily: 'Outfit', fontSize: 22, fontWeight: FontWeight.bold)),
                const Text('Senior Loan Officer', style: TextStyle(fontFamily: 'Open Sans', color: Color(0xFF70796D))),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16), side: const BorderSide(color: Color(0xFFD7DED3))),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: const [
                  Text('Employee ID: EMP-LO-2026-08', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                  SizedBox(height: 8),
                  Text('Department: Lending & Credit Operations', style: TextStyle(fontSize: 14)),
                  SizedBox(height: 8),
                  Text('Email: jordan.lee@maiscoop.org', style: TextStyle(fontSize: 14)),
                  SizedBox(height: 8),
                  Text('Contact Number: +1 (555) 382-9100', style: TextStyle(fontSize: 14)),
                  SizedBox(height: 8),
                  Text('Office Location: Main Branch, Floor 3', style: TextStyle(fontSize: 14)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
