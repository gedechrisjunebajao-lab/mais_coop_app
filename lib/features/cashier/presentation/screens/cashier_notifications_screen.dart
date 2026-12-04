import 'package:flutter/material.dart';
import '../../../loan_officer/data/loan_application_store.dart';

class CashierNotificationsScreen extends StatelessWidget {
  final VoidCallback? onBack;

  const CashierNotificationsScreen({super.key, this.onBack});

  @override
  Widget build(BuildContext context) {
    final notifs = loanAppStore.getNotificationsFor('cashier');

    return Scaffold(
      appBar: AppBar(
        title: const Text('Cashier Notifications'),
        backgroundColor: const Color(0xFF007A5E),
        foregroundColor: Colors.white,
        leading: onBack != null
            ? IconButton(icon: const Icon(Icons.arrow_back), onPressed: onBack)
            : null,
      ),
      body: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: notifs.isEmpty ? 1 : notifs.length,
        itemBuilder: (context, index) {
          if (notifs.isEmpty) {
            return const Center(
              child: Padding(
                padding: EdgeInsets.only(top: 40),
                child: Text('No notifications at this time.', style: TextStyle(color: Color(0xFF6B7280))),
              ),
            );
          }
          final n = notifs[index];
          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: n.isRead ? Colors.white : const Color(0xFFF0FDF4),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(n.title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF1E293B))),
                    Text(n.timestamp, style: const TextStyle(fontSize: 11, color: Color(0xFF6B7280))),
                  ],
                ),
                const SizedBox(height: 6),
                Text(n.message, style: const TextStyle(fontSize: 13, color: Color(0xFF4B5563))),
              ],
            ),
          );
        },
      ),
    );
  }
}
