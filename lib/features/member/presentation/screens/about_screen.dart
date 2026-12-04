import 'package:flutter/material.dart';

class AboutScreen extends StatelessWidget {
  final VoidCallback? onBack;

  const AboutScreen({super.key, this.onBack});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        if (onBack != null) ...[
          GestureDetector(
            onTap: onBack,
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
        const Text('About', style: TextStyle(fontFamily: 'Outfit', fontWeight: FontWeight.bold, fontSize: 20, color: Color(0xFF172014))),
        const SizedBox(height: 16),
        Center(
          child: Column(
            children: [
              Container(
                width: 80,
                height: 80,
                decoration: BoxDecoration(
                  color: const Color(0xFF2A7C13),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Center(
                  child: Text(
                    'M',
                    style: TextStyle(fontFamily: 'Outfit', fontSize: 44, fontWeight: FontWeight.bold, color: Colors.white),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              const Text(
                'Mais Cooperative Mobile',
                style: TextStyle(fontFamily: 'Outfit', fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF172014)),
              ),
              const SizedBox(height: 4),
              const Text(
                'Version 1.0.0 (Build 100)',
                style: TextStyle(fontFamily: 'Open Sans', fontSize: 13, color: Color(0xFF70796D)),
              ),
            ],
          ),
        ),
        const SizedBox(height: 32),
        const Text('Legal & Compliance', style: TextStyle(fontFamily: 'Outfit', fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF172014))),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFD7DED3)),
          ),
          child: Column(
            children: [
              _buildLegalRow('Terms of Service', context),
              const Divider(height: 1),
              _buildLegalRow('Privacy Policy', context),
              const Divider(height: 1),
              _buildLegalRow('Open-Source Licenses', context),
            ],
          ),
        ),
        const SizedBox(height: 24),
        const Text('Organization Info', style: TextStyle(fontFamily: 'Outfit', fontWeight: FontWeight.bold, fontSize: 15, color: Color(0xFF172014))),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFD7DED3)),
          ),
          child: const Text(
            'Mais Cooperative is a trusted financial cooperative dedicated to empowering members through equitable financial services, reliable savings, and accessible credit facilities.\n\n© 2026 Mais Cooperative. All rights reserved.',
            style: TextStyle(fontFamily: 'Open Sans', fontSize: 13, color: Color(0xFF4C5549), height: 1.4),
          ),
        ),
      ],
    );
  }

  Widget _buildLegalRow(String title, BuildContext context) {
    return InkWell(
      onTap: () {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Opening $title...')));
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(title, style: const TextStyle(fontFamily: 'Open Sans', fontSize: 14, color: Color(0xFF172014))),
            const Icon(Icons.chevron_right, size: 18, color: Color(0xFF70796D)),
          ],
        ),
      ),
    );
  }
}
