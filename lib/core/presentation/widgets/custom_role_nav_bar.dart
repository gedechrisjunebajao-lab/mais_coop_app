import 'package:flutter/material.dart';

import 'package:mais_coop_app/features/auth/domain/entities/user_entity.dart';

class CustomRoleNavBar extends StatelessWidget {
  final UserRole role;
  final int currentIndex;
  final ValueChanged<int> onTabSelected;

  const CustomRoleNavBar({
    super.key,
    required this.role,
    required this.currentIndex,
    required this.onTabSelected,
  });

  @override
  Widget build(BuildContext context) {
    final tabs = _tabsForRole(role);
    final colorScheme = Theme.of(context).colorScheme;

    return NavigationBar(
      selectedIndex: currentIndex,
      onDestinationSelected: onTabSelected,
      backgroundColor: colorScheme.surface,
      indicatorColor: colorScheme.secondaryContainer,
      destinations: [
        for (final tab in tabs)
          NavigationDestination(
            icon: Icon(tab.icon),
            selectedIcon: Icon(tab.selectedIcon),
            label: tab.label,
          ),
      ],
    );
  }

  List<_RoleNavTab> _tabsForRole(UserRole role) => switch (role) {
    UserRole.member => const [
      _RoleNavTab(
        'Account',
        Icons.account_balance_wallet_outlined,
        Icons.account_balance_wallet,
      ),
      _RoleNavTab('Loans', Icons.request_quote_outlined, Icons.request_quote),
      _RoleNavTab('Profile', Icons.person_outline, Icons.person),
    ],
    UserRole.loanOfficer => const [
      _RoleNavTab('Pipelines', Icons.dashboard_outlined, Icons.dashboard),
      _RoleNavTab('Queue', Icons.fact_check_outlined, Icons.fact_check),
      _RoleNavTab('Audits', Icons.policy_outlined, Icons.policy),
    ],
    UserRole.accountingOfficer => const [
      _RoleNavTab(
        'Ledger',
        Icons.account_balance_outlined,
        Icons.account_balance,
      ),
      _RoleNavTab(
        'Statements',
        Icons.receipt_long_outlined,
        Icons.receipt_long,
      ),
      _RoleNavTab('Certifications', Icons.verified_outlined, Icons.verified),
    ],
    UserRole.bookkeepingOfficer => const [
      _RoleNavTab('Postings', Icons.menu_book_outlined, Icons.menu_book),
      _RoleNavTab('Vouchers', Icons.post_add_outlined, Icons.post_add),
      _RoleNavTab(
        'Journals',
        Icons.library_books_outlined,
        Icons.library_books,
      ),
    ],
    UserRole.cashier => const [
      _RoleNavTab(
        'Terminal',
        Icons.point_of_sale_outlined,
        Icons.point_of_sale,
      ),
      _RoleNavTab('Payments', Icons.payments_outlined, Icons.payments),
      _RoleNavTab(
        'Settlement',
        Icons.receipt_long_outlined,
        Icons.receipt_long,
      ),
    ],
    UserRole.headAdmin => const [
      _RoleNavTab(
        'Overview',
        Icons.space_dashboard_outlined,
        Icons.space_dashboard,
      ),
      _RoleNavTab('Personnel', Icons.groups_outlined, Icons.groups),
      _RoleNavTab('Security', Icons.security_outlined, Icons.security),
    ],
    UserRole.itAdmin => const [
      _RoleNavTab('Health', Icons.monitor_heart_outlined, Icons.monitor_heart),
      _RoleNavTab('Security', Icons.security_outlined, Icons.security),
      _RoleNavTab('Backups', Icons.storage_outlined, Icons.storage),
    ],
    UserRole.employee => const [
      _RoleNavTab('Home', Icons.home_outlined, Icons.home),
      _RoleNavTab('Operations', Icons.work_outline, Icons.work),
      _RoleNavTab('Profile', Icons.person_outline, Icons.person),
    ],
  };
}

class RoleSectionPlaceholder extends StatelessWidget {
  final String title;
  final String description;
  final IconData icon;

  const RoleSectionPlaceholder({
    super.key,
    required this.title,
    required this.description,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 52, color: theme.colorScheme.primary),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Text(
              description,
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium,
            ),
          ],
        ),
      ),
    );
  }
}

class _RoleNavTab {
  final String label;
  final IconData icon;
  final IconData selectedIcon;

  const _RoleNavTab(this.label, this.icon, this.selectedIcon);
}
