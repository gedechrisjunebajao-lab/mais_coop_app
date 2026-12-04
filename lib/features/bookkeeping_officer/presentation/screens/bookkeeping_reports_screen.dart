import 'package:flutter/material.dart';

/// Report generation and export are server-authoritative operations.
///
/// The cooperative API does not expose a reporting or export endpoint yet, so
/// this screen must not total, generate, or export financial data on the device.
class BookkeepingReportsScreen extends StatelessWidget {
  const BookkeepingReportsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: const [
          Text(
            'Bookkeeping Reports & Analytics',
            style: TextStyle(
              fontFamily: 'Outfit',
              fontSize: 22,
              fontWeight: FontWeight.bold,
              color: Color(0xFF172014),
            ),
          ),
          SizedBox(height: 4),
          Text(
            'Pre-audit summaries, financial verification audits, and reconciliation statistics.',
            style: TextStyle(
              fontFamily: 'Open Sans',
              fontSize: 13,
              color: Color(0xFF4C5549),
            ),
          ),
          SizedBox(height: 20),
          _UnavailableReportsCard(),
        ],
      ),
    );
  }
}

class _UnavailableReportsCard extends StatelessWidget {
  const _UnavailableReportsCard();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF9FBFB),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFD7DED3)),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.cloud_off, color: Color(0xFF70796D)),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Reports are not available from the server yet.',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
              ),
            ],
          ),
          SizedBox(height: 8),
          Text(
            'The mobile client does not total, generate, print, or export '
            'bookkeeping reports on the device. Those actions require a backend '
            'reporting endpoint.',
            style: TextStyle(color: Color(0xFF70796D), height: 1.5),
          ),
        ],
      ),
    );
  }
}
