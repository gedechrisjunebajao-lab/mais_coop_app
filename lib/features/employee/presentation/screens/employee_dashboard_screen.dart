import 'package:flutter/material.dart';

import '../../../../core/policy/clasecco_policy.dart';
import '../../../../core/presentation/widgets/custom_role_nav_bar.dart';
import '../../../../core/presentation/widgets/logout_button.dart';
import '../../../../shared/widgets/policy_sliding_cards.dart';
import '../../../auth/domain/entities/user_entity.dart';
import '../../domain/entities/employee_dashboard_entity.dart';

class EmployeeDashboardScreen extends StatefulWidget {
  final EmployeeDashboardEntity? entity;

  const EmployeeDashboardScreen({super.key, this.entity});

  @override
  State<EmployeeDashboardScreen> createState() =>
      _EmployeeDashboardScreenState();
}

class _EmployeeDashboardScreenState extends State<EmployeeDashboardScreen> {
  int _currentTabIndex = 0;

  @override
  Widget build(BuildContext context) {
    final employeeName = widget.entity?.employeeName ?? 'CLASECCO Employee';
    final roleTitle = widget.entity?.roleTitle ?? 'Staff';

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7F4),
      appBar: AppBar(
        title: const Text('CLASECCO Employee Portal'),
        centerTitle: true,
        actions: const [LogoutButton()],
      ),
      body: IndexedStack(
        index: _currentTabIndex,
        children: [
          _buildHomeTab(employeeName, roleTitle),
          _buildOperationsTab(),
          _buildProfileTab(employeeName, roleTitle),
        ],
      ),
      bottomNavigationBar: CustomRoleNavBar(
        role: UserRole.employee,
        currentIndex: _currentTabIndex,
        onTabSelected: (index) => setState(() => _currentTabIndex = index),
      ),
    );
  }

  Widget _buildHomeTab(String employeeName, String roleTitle) {
    final policyCards =
        ClaseccoPolicyDirectory.employeePolicyCards(roleTitle: roleTitle);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: Color(0xFFD7DED3)),
          ),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Welcome, $employeeName',
                  style: const TextStyle(
                    fontFamily: 'Outfit',
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF172014),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$roleTitle • ${ClaseccoPolicyConstants.coopFullName}',
                  style: const TextStyle(
                    fontFamily: 'Open Sans',
                    fontSize: 12,
                    color: Color(0xFF4C5549),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        PolicySlidingCards(
          sectionTitle: 'CLASECCO 2026 Employee & Operations Policy',
          cards: policyCards,
        ),
        const SizedBox(height: 16),
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: Color(0xFFD7DED3)),
          ),
          child: const Padding(
            padding: EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Daily Compliance Checklist',
                  style: TextStyle(
                    fontFamily: 'Outfit',
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                SizedBox(height: 8),
                Text('• Office Hours: Mon–Sat, 8:00 AM–12:00 NN & 1:00 PM–5:00 PM'),
                SizedBox(height: 4),
                Text('• Banking Deposit Cutoff: Daily cash reconciled by 2:30 PM'),
                SizedBox(height: 4),
                Text('• Disbursement Control: Official Cooperative Check only (9 AM–2 PM Mon–Fri)'),
                SizedBox(height: 4),
                Text('• RA 10173: Strict borrower & member data privacy'),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildOperationsTab() {
    final policyCards =
        ClaseccoPolicyDirectory.employeePolicyCards(roleTitle: 'Operations');
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        const Text(
          'Cooperative Operation Standards',
          style: TextStyle(
            fontFamily: 'Outfit',
            fontSize: 18,
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),
        for (final card in policyCards)
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    card.title,
                    style: TextStyle(
                      fontFamily: 'Outfit',
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: card.accentColor,
                    ),
                  ),
                  const SizedBox(height: 6),
                  ...card.fullDetails.map(
                    (line) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text('• $line', style: const TextStyle(fontSize: 13)),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildProfileTab(String employeeName, String roleTitle) {
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  employeeName,
                  style: const TextStyle(
                    fontFamily: 'Outfit',
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text('Role: $roleTitle'),
                const SizedBox(height: 4),
                const Text('Probationary Period: 6 months'),
                const SizedBox(height: 4),
                const Text('Resignation Notice: Minimum 2 months written notice'),
                const SizedBox(height: 4),
                const Text('Regular Leave Benefit: 5 days SIL with pay'),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
