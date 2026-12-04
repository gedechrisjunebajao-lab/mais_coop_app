import 'package:flutter/material.dart';

import '../../domain/entities/member_entity.dart';
import 'settings_privacy_screen.dart';
import 'language_screen.dart';
import 'help_support_screen.dart';
import 'about_screen.dart';

class MemberMoreScreen extends StatelessWidget {
  final MemberEntity? member;
  final Future<void> Function()? onConfirmLogout;
  final VoidCallback? onNavigateSettings;
  final VoidCallback? onNavigateLanguage;
  final VoidCallback? onNavigateHelp;
  final VoidCallback? onNavigateAbout;

  const MemberMoreScreen({
    super.key,
    this.member,
    this.onConfirmLogout,
    this.onNavigateSettings,
    this.onNavigateLanguage,
    this.onNavigateHelp,
    this.onNavigateAbout,
  });

  Future<void> _showLogoutDialog(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text(
          'Are you sure you want to log out?',
          textAlign: TextAlign.center,
          style: TextStyle(fontFamily: 'Outfit', fontWeight: FontWeight.bold),
        ),
        actionsAlignment: MainAxisAlignment.spaceEvenly,
        actions: [
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF76C457),
              foregroundColor: const Color(0xFF172014),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Yes'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFE55353),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('No'),
          ),
        ],
      ),
    );

    if (confirmed == true && context.mounted) {
      await onConfirmLogout?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'More Options',
            style: TextStyle(fontFamily: 'Outfit', fontSize: 22, fontWeight: FontWeight.bold, color: Color(0xFF172014)),
          ),
          const SizedBox(height: 16),
          const _MenuSectionHeader('Preferences & Security'),
          const SizedBox(height: 8),
          _buildMenuRow(
            context,
            Icons.settings_outlined,
            'Settings & Privacy',
            onNavigateSettings ?? () => Navigator.push(context, MaterialPageRoute(builder: (_) => const SettingsPrivacyScreen())),
          ),
          const SizedBox(height: 8),
          _buildMenuRow(
            context,
            Icons.language,
            'Language',
            onNavigateLanguage ?? () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LanguageScreen())),
          ),
          const SizedBox(height: 20),
          const _MenuSectionHeader('Support & Legal'),
          const SizedBox(height: 8),
          _buildMenuRow(
            context,
            Icons.help_outline,
            'Help & Support',
            onNavigateHelp ?? () => Navigator.push(context, MaterialPageRoute(builder: (_) => const HelpSupportScreen())),
          ),
          const SizedBox(height: 8),
          _buildMenuRow(
            context,
            Icons.info_outline,
            'About',
            onNavigateAbout ?? () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AboutScreen())),
          ),
          const SizedBox(height: 24),
          InkWell(
            onTap: () => _showLogoutDialog(context),
            borderRadius: BorderRadius.circular(14),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              decoration: BoxDecoration(
                color: const Color(0xFFFCEAEA),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFA52B2B).withValues(alpha: 0.4)),
              ),
              child: const Row(
                children: [
                  Icon(Icons.logout, color: Color(0xFFA52B2B)),
                  SizedBox(width: 12),
                  Text(
                    'Log Out',
                    style: TextStyle(
                      fontFamily: 'Open Sans',
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFFA52B2B),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          const Center(
            child: Text(
              'Mais Coop Member v1.0.0',
              style: TextStyle(fontFamily: 'Open Sans', fontSize: 12, color: Color(0xFF70796D)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMenuRow(BuildContext context, IconData icon, String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFD7DED3)),
        ),
        child: Row(
          children: [
            Icon(icon, color: const Color(0xFF4C5549), size: 22),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                label,
                style: const TextStyle(
                  fontFamily: 'Open Sans',
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF172014),
                ),
              ),
            ),
            const Icon(Icons.chevron_right, color: Color(0xFF70796D), size: 18),
          ],
        ),
      ),
    );
  }
}

class _MenuSectionHeader extends StatelessWidget {
  final String title;

  const _MenuSectionHeader(this.title);

  @override
  Widget build(BuildContext context) => Text(
    title,
    style: const TextStyle(
      fontFamily: 'Outfit',
      fontSize: 13,
      fontWeight: FontWeight.bold,
      color: Color(0xFF4C5549),
    ),
  );
}
