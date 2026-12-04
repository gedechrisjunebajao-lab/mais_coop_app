import 'package:flutter/material.dart';

class MemberHeader extends StatelessWidget {
  final String memberName;
  final String roleName;
  final VoidCallback? onProfileToggle;
  final VoidCallback? onNotificationToggle;

  const MemberHeader({
    super.key,
    required this.memberName,
    required this.roleName,
    this.onProfileToggle,
    this.onNotificationToggle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Color(0xFF2A7C13),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
      child: SafeArea(
        bottom: false,
        child: Row(
          children: [
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(10.0),
              ),
              child: const Center(
                child: Text(
                  'M',
                  style: TextStyle(
                    fontFamily: 'Outfit',
                    fontSize: 24,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF2A7C13),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Mais Coop Member',
                    style: TextStyle(
                      fontFamily: 'Outfit',
                      color: Colors.white,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    memberName,
                    style: const TextStyle(
                      fontFamily: 'Open Sans',
                      color: Colors.white70,
                      fontSize: 13,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              icon: const Icon(Icons.notifications, color: Colors.white, size: 26),
              onPressed: onNotificationToggle,
            ),
            IconButton(
              icon: const Icon(Icons.account_circle, color: Colors.white, size: 28),
              onPressed: onProfileToggle,
            ),
          ],
        ),
      ),
    );
  }
}
