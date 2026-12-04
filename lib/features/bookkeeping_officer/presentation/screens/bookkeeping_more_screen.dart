import 'package:flutter/material.dart';

import '../../../../core/presentation/widgets/module_catalogue_tile.dart';

class BookkeepingMoreScreen extends StatelessWidget {
  final VoidCallback onConfirmLogout;
  final VoidCallback onNavigateProfile;
  final VoidCallback onNavigateSettings;
  final VoidCallback onNavigateSecurity;
  final VoidCallback onNavigateHelp;
  final VoidCallback onNavigateAbout;

  const BookkeepingMoreScreen({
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
            'Bookkeeping Account Settings',
            style: TextStyle(
              fontFamily: 'Outfit',
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Color(0xFF172014),
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Manage staff profile, pre-audit preferences, financial security credentials, and support.',
            style: TextStyle(
              fontFamily: 'Open Sans',
              fontSize: 13,
              color: Color(0xFF4C5549),
            ),
          ),
          const SizedBox(height: 20),
          const ModuleCatalogueEntryTile(),
          _buildMenuCard(
            context,
            icon: Icons.person_outline,
            title: 'My Profile',
            subtitle: 'View and edit employee profile details',
            onTap: onNavigateProfile,
          ),
          _buildMenuCard(
            context,
            icon: Icons.settings_outlined,
            title: 'Settings & Privacy',
            subtitle: 'Display preferences and data options',
            onTap: onNavigateSettings,
          ),
          _buildMenuCard(
            context,
            icon: Icons.lock_outline,
            title: 'Login & Security',
            subtitle: 'Change password and security credentials',
            onTap: onNavigateSecurity,
          ),
          _buildMenuCard(
            context,
            icon: Icons.help_outline,
            title: 'Help & Support',
            subtitle: 'FAQ and financial technical support',
            onTap: onNavigateHelp,
          ),
          _buildMenuCard(
            context,
            icon: Icons.info_outline,
            title: 'About MAIS COOP',
            subtitle: 'App version, cooperative charter, and info',
            onTap: onNavigateAbout,
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: () {
              showDialog(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Confirm Logout'),
                  content: const Text(
                    'Are you sure you want to log out of your Bookkeeping Officer account?',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel'),
                    ),
                    ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.red,
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () {
                        Navigator.pop(ctx);
                        onConfirmLogout();
                      },
                      child: const Text('Logout'),
                    ),
                  ],
                ),
              );
            },
            icon: const Icon(Icons.logout),
            label: const Text('Logout Session'),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFFEE2E2),
              foregroundColor: Colors.red[800],
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
              elevation: 0,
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
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFD7DED3)),
      ),
      elevation: 0,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: const Color(0xFFE6F4EA),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: const Color(0xFF2CB580)),
        ),
        title: Text(
          title,
          style: const TextStyle(
            fontFamily: 'Outfit',
            fontWeight: FontWeight.bold,
            fontSize: 16,
          ),
        ),
        subtitle: Text(
          subtitle,
          style: const TextStyle(
            fontFamily: 'Open Sans',
            fontSize: 12,
            color: Color(0xFF70796D),
          ),
        ),
        trailing: const Icon(
          Icons.arrow_forward_ios,
          size: 14,
          color: Color(0xFF70796D),
        ),
        onTap: onTap,
      ),
    );
  }
}
