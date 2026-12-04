import 'package:flutter/material.dart';

class SettingsPrivacyScreen extends StatefulWidget {
  final VoidCallback? onBack;

  const SettingsPrivacyScreen({super.key, this.onBack});

  @override
  State<SettingsPrivacyScreen> createState() => _SettingsPrivacyScreenState();
}

class _SettingsPrivacyScreenState extends State<SettingsPrivacyScreen> {
  bool _pushNotifs = true;
  bool _emailAlerts = true;
  bool _soundEnabled = true;
  bool _dataSharing = false;
  bool _profilePublic = true;
  String _themeMode = 'System Default';

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (widget.onBack != null) ...[
          GestureDetector(
            onTap: widget.onBack,
            child: Row(
              children: const [
                Icon(Icons.arrow_back, size: 18, color: Color(0xFF172014)),
                SizedBox(width: 6),
                Text(
                  'Back to More',
                  style: TextStyle(
                    fontFamily: 'Open Sans',
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF172014),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        const Text('Settings & Privacy', style: TextStyle(fontFamily: 'Outfit', fontWeight: FontWeight.bold, fontSize: 20, color: Color(0xFF172014))),
        const SizedBox(height: 16),
        const Text('Account Security', style: TextStyle(fontFamily: 'Outfit', fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF172014))),
        const SizedBox(height: 8),
        _buildCard([
          _buildActionRow('Change Password', Icons.lock_outline, () {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Password changes are not available from the server yet.')));
          }),
          const Divider(height: 1),
          _buildActionRow('Two-Factor Authentication (2FA)', Icons.security_outlined, () {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Two-factor authentication settings are not available from the server yet.')));
          }),
          const Divider(height: 1),
          _buildActionRow('Active Login Sessions', Icons.devices, () {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Active login sessions are managed by the server and are not available yet.')));
          }),
        ]),
        const SizedBox(height: 24),
        const Text('Notification Preferences', style: TextStyle(fontFamily: 'Outfit', fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF172014))),
        const SizedBox(height: 8),
        _buildCard([
          _buildSwitchRow('Push Notifications', _pushNotifs, (v) => setState(() => _pushNotifs = v)),
          const Divider(height: 1),
          _buildSwitchRow('Email Alerts', _emailAlerts, (v) => setState(() => _emailAlerts = v)),
          const Divider(height: 1),
          _buildSwitchRow('In-App Sounds', _soundEnabled, (v) => setState(() => _soundEnabled = v)),
        ]),
        const SizedBox(height: 24),
        const Text('App Appearance', style: TextStyle(fontFamily: 'Outfit', fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF172014))),
        const SizedBox(height: 8),
        _buildCard([
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text('Theme Mode', style: TextStyle(fontFamily: 'Open Sans', fontSize: 14, color: Color(0xFF172014))),
                DropdownButton<String>(
                  value: _themeMode,
                  items: const [
                    DropdownMenuItem(value: 'Light Mode', child: Text('Light Mode')),
                    DropdownMenuItem(value: 'Dark Mode', child: Text('Dark Mode')),
                    DropdownMenuItem(value: 'System Default', child: Text('System Default')),
                  ],
                  onChanged: (val) {
                    if (val != null) setState(() => _themeMode = val);
                  },
                ),
              ],
            ),
          ),
        ]),
        const SizedBox(height: 24),
        const Text('Data & Privacy Controls', style: TextStyle(fontFamily: 'Outfit', fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF172014))),
        const SizedBox(height: 8),
        _buildCard([
          _buildSwitchRow('Analytics & Data Sharing', _dataSharing, (v) => setState(() => _dataSharing = v)),
          const Divider(height: 1),
          _buildSwitchRow('Public Profile Visibility', _profilePublic, (v) => setState(() => _profilePublic = v)),
          const Divider(height: 1),
          _buildActionRow('Clear App Cache', Icons.cleaning_services_outlined, () {
            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('App cache clearing is not implemented in this build.')));
          }),
        ]),
      ],
    );
  }

  Widget _buildCard(List<Widget> children) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFD7DED3)),
      ),
      child: Column(children: children),
    );
  }

  Widget _buildActionRow(String label, IconData icon, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(icon, size: 20, color: const Color(0xFF4C5549)),
            const SizedBox(width: 12),
            Expanded(child: Text(label, style: const TextStyle(fontFamily: 'Open Sans', fontSize: 14, color: Color(0xFF172014)))),
            const Icon(Icons.chevron_right, size: 18, color: Color(0xFF70796D)),
          ],
        ),
      ),
    );
  }

  Widget _buildSwitchRow(String label, bool value, ValueChanged<bool> onChanged) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(fontFamily: 'Open Sans', fontSize: 14, color: Color(0xFF172014))),
          Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: const Color(0xFF2A7C13),
          ),
        ],
      ),
    );
  }
}
