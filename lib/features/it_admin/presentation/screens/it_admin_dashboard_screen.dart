import 'package:flutter/material.dart';

import '../../../../app/router.dart' show performSafeLogout;
import '../../../../core/policy/clasecco_policy.dart';
import '../../../../shared/widgets/policy_sliding_cards.dart';

/// /** Requirement: System Requirement - Mais Coop.docx - IT Admin Dashboard & System Maintenance UI/UX */
class ItAdminDashboardScreen extends StatelessWidget {
  const ItAdminDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAF6),
      appBar: AppBar(
        title: const Text(
          'IT Admin Portal — System Maintenance',
          style: TextStyle(
            fontFamily: 'Outfit',
            fontWeight: FontWeight.bold,
            fontSize: 18,
          ),
        ),
        actions: [
          IconButton(
            tooltip: 'Log Out',
            icon: const Icon(Icons.logout),
            onPressed: () => performSafeLogout(context),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: Color(0xFFD7DED3)),
            ),
            color: Colors.white,
            child: const Padding(
              padding: EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'System Health & Infrastructure',
                    style: TextStyle(
                      fontFamily: 'Outfit',
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF007A5E),
                    ),
                  ),
                  SizedBox(height: 16),
                  _HealthRow(
                    label: 'Database Status',
                    status: 'Not reported by the server',
                    isHealthy: false,
                  ),
                  SizedBox(height: 12),
                  _HealthRow(
                    label: 'Transaction Sessions',
                    status: 'Not reported by the server',
                    isHealthy: false,
                  ),
                  SizedBox(height: 12),
                  _HealthRow(
                    label: 'API Status',
                    status: 'Not reported by the server',
                    isHealthy: false,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 20),
          PolicySlidingCards(
            sectionTitle: 'CLASECCO 2026 Data Security & Employee Policy',
            cards: ClaseccoPolicyDirectory.employeePolicyCards(
              roleTitle: 'IT Admin',
            ),
          ),
          const SizedBox(height: 20),
          const Text(
            'IT Admin Core Responsibilities',
            style: TextStyle(
              fontFamily: 'Outfit',
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Color(0xFF172014),
            ),
          ),
          const SizedBox(height: 12),
          _buildActionCard(
            context,
            icon: Icons.security,
            title: 'Audit Logs & Security Inspection',
            subtitle: 'Review immutable system audit logs, employee actions, and financial transaction trails',
          ),
          _buildActionCard(
            context,
            icon: Icons.people_outline,
            title: 'User & Role Access Management',
            subtitle: 'Configure role permissions across Member, Loan Officer, Accounting, Bookkeeping, Cashier, and Admin',
          ),
          _buildActionCard(
            context,
            icon: Icons.storage,
            title: 'Database Backup & Recovery',
            subtitle: 'Manage automated daily snapshots, data isolation, and staging-to-production consistency',
          ),
          _buildActionCard(
            context,
            icon: Icons.network_check,
            title: 'API & Integration Health Monitoring',
            subtitle: 'Monitor endpoint response latency, error codes, and connection pools',
          ),
        ],
      ),
    );
  }

  Widget _buildActionCard(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: const BorderSide(color: Color(0xFFD7DED3)),
      ),
      color: Colors.white,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(16),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 8,
          ),
          leading: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFE6F4EA),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: const Color(0xFF007A5E)),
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
          onTap: () {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  '$title is not available from the server yet.',
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

class _HealthRow extends StatelessWidget {
  final String label;
  final String status;
  final bool isHealthy;

  const _HealthRow({
    required this.label,
    required this.status,
    required this.isHealthy,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontFamily: 'Open Sans',
            fontSize: 14,
            color: Color(0xFF4C5549),
          ),
        ),
        Row(
          children: [
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(
                color: isHealthy ? const Color(0xFF10B981) : Colors.red,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 8),
            Text(
              status,
              style: TextStyle(
                fontFamily: 'Open Sans',
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: isHealthy ? const Color(0xFF065F46) : Colors.red,
              ),
            ),
          ],
        ),
      ],
    );
  }
}
