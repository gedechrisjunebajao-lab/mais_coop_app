import 'package:flutter/material.dart';

import '../../../../core/presentation/widgets/module_catalogue_tile.dart';

class CashierMoreScreen extends StatelessWidget {
  final VoidCallback onConfirmLogout;
  final VoidCallback onNavigateProfile;
  final VoidCallback onNavigateSettings;
  final VoidCallback onNavigateSecurity;
  final VoidCallback onNavigateHelp;
  final VoidCallback onNavigateAbout;

  const CashierMoreScreen({
    super.key,
    required this.onConfirmLogout,
    required this.onNavigateProfile,
    required this.onNavigateSettings,
    required this.onNavigateSecurity,
    required this.onNavigateHelp,
    required this.onNavigateAbout,
  });

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          const Text(
            'More Options',
            style: TextStyle(
              fontFamily: 'Outfit',
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Color(0xFF172014),
            ),
          ),
          const SizedBox(height: 16),
          const ModuleCatalogueEntryTile(),
          _buildMenuCard(
            context,
            icon: Icons.person_outline,
            title: 'Cashier Profile',
            subtitle: 'View employee ID, department, and credentials',
            onTap: onNavigateProfile,
          ),
          _buildMenuCard(
            context,
            icon: Icons.settings_outlined,
            title: 'Settings & Preferences',
            subtitle: 'Terminal settings and receipt print preferences',
            onTap: onNavigateSettings,
          ),
          _buildMenuCard(
            context,
            icon: Icons.security_outlined,
            title: 'Login & Security',
            subtitle: 'Login and session security',
            onTap: onNavigateSecurity,
          ),
          _buildMenuCard(
            context,
            icon: Icons.help_outline,
            title: 'Help & Support',
            subtitle: 'Disbursement guidelines and FAQ',
            onTap: onNavigateHelp,
          ),
          _buildMenuCard(
            context,
            icon: Icons.info_outline,
            title: 'About MAIS COOP',
            subtitle: 'Version 1.0.0 • Treasury Module',
            onTap: onNavigateAbout,
          ),
          const SizedBox(height: 24),
          ElevatedButton.icon(
            onPressed: onConfirmLogout,
            icon: const Icon(Icons.logout),
            label: const Text('Log Out'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
              minimumSize: const Size(double.infinity, 48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMenuCard(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: Color(0xFFE2E8F0)),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: ListTile(
          leading: Icon(icon, color: const Color(0xFF007A5E)),
          title: Text(
            title,
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
          ),
          subtitle: Text(
            subtitle,
            style: const TextStyle(fontSize: 12, color: Color(0xFF6B7280)),
          ),
          trailing: const Icon(Icons.chevron_right, color: Color(0xFF9CA3AF)),
          onTap: onTap,
        ),
      ),
    );
  }
}
