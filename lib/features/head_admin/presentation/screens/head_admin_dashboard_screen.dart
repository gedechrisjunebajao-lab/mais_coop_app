import 'package:flutter/material.dart';

import '../../../../app/dependency_injection.dart';
import '../../../../core/policy/clasecco_policy.dart';
import '../../../../core/presentation/widgets/dashboard_state_views.dart';
import '../../../../core/presentation/widgets/logout_button.dart';
import '../../../../core/presentation/widgets/module_catalogue_tile.dart';
import '../../../../core/utils/data_state.dart';
import '../../../../shared/widgets/policy_sliding_cards.dart';
import '../../domain/entities/head_admin_dashboard_entity.dart';
import '../../domain/repositories/head_admin_repository.dart';
import '../widgets/admin_global_header.dart';
import '../widgets/admin_metrics_grid.dart';
import '../widgets/admin_welcome_banner.dart';
import '../widgets/admin_workflow_checklist_card.dart';
import '../widgets/head_admin_bottom_nav_bar.dart';
import '../widgets/ready_for_approval_banner.dart';
import 'head_admin_workspace_screens.dart';
import 'head_admin_profile_screen.dart';
import '../../../shared/presentation/screens/shared_capital_list_screen.dart';

class HeadAdminDashboardScreen extends StatefulWidget {
  final HeadAdminDashboardEntity? entity;

  const HeadAdminDashboardScreen({super.key, this.entity});

  @override
  State<HeadAdminDashboardScreen> createState() =>
      _HeadAdminDashboardScreenState();
}

class _HeadAdminDashboardScreenState extends State<HeadAdminDashboardScreen> {
  int _currentTabIndex = 0;
  late DataState<HeadAdminDashboardEntity> _state;

  @override
  void initState() {
    super.initState();
    final entity = widget.entity;
    _state = entity == null ? const DataLoading() : DataSuccess(entity);
    if (entity == null) _loadDashboard();
  }

  Future<void> _loadDashboard({bool preserveContent = false}) async {
    if (!preserveContent && mounted) {
      setState(() => _state = const DataLoading());
    }
    try {
      final entity = await sl<HeadAdminRepository>().getDashboard();
      if (mounted) setState(() => _state = DataSuccess(entity));
    } catch (error) {
      if (mounted) setState(() => _state = DataFailure(error));
    }
  }

  void _showLoanPolicyDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Loan Eligibility Rules'),
        content: const Text(
          'Loan eligibility rules are configured and enforced by the '
          'cooperative server. Editing them from this app is not available yet.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: const Text('Head Admin Dashboard'),
      actions: const [LogoutButton()],
    ),
    body: IndexedStack(
      index: _currentTabIndex,
      children: [
        _buildDashboardContent(),
        const HeadAdminApprovalsScreen(),
        const HeadAdminLoansScreen(),
        const HeadAdminReportsScreen(),
        _buildMoreContent(context),
      ],
    ),
    bottomNavigationBar: HeadAdminBottomNavBar(
      selectedIndex: _currentTabIndex,
      onItemTapped: (index) {
        setState(() => _currentTabIndex = index);
      },
    ),
  );

  Widget _buildMoreContent(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      const Text(
        'Administration',
        style: TextStyle(
          fontFamily: 'Outfit',
          fontSize: 22,
          fontWeight: FontWeight.bold,
        ),
      ),
      const SizedBox(height: 12),
      const ModuleCatalogueEntryTile(),
      Card(
        child: ListTile(
          leading: const Icon(Icons.account_balance_wallet),
          title: const Text('Member Capital List'),
          subtitle: const Text('Monitor centralized member capital and equity'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const SharedCapitalListScreen(),
            ),
          ),
        ),
      ),
      Card(
        child: ListTile(
          leading: const Icon(Icons.tune),
          title: const Text('Loan Eligibility Rules'),
          subtitle: const Text(
            'Configure minimums, multiplier, and maximum loanable amount',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _showLoanPolicyDialog(context),
        ),
      ),
      Card(
        child: ListTile(
          leading: const Icon(Icons.people_outline),
          title: const Text('Manage Members'),
          subtitle: const Text('View synchronized member records'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const HeadAdminMembersScreen(),
            ),
          ),
        ),
      ),
      Card(
        child: ListTile(
          leading: const Icon(Icons.badge_outlined),
          title: const Text('Manage Employees'),
          subtitle: const Text(
            'Loan, accounting, bookkeeping, and cashier staff',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const HeadAdminEmployeesScreen(),
            ),
          ),
        ),
      ),
      Card(
        child: ListTile(
          leading: const Icon(Icons.receipt_long_outlined),
          title: const Text('Transactions'),
          subtitle: const Text('System-wide release transactions'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const HeadAdminTransactionsScreen(),
            ),
          ),
        ),
      ),
      Card(
        child: ListTile(
          leading: const Icon(Icons.notifications_outlined),
          title: const Text('Notifications'),
          subtitle: const Text('Head Admin system alerts'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => const HeadAdminNotificationsScreen(),
            ),
          ),
        ),
      ),
      const Card(
        child: ListTile(
          leading: Icon(Icons.security_outlined),
          title: Text('System Audit History'),
          subtitle: Text(
            'Final decisions and cash releases are preserved in application history.',
          ),
        ),
      ),
    ],
  );

  Widget _buildDashboardContent() => RefreshIndicator(
    onRefresh: () => _loadDashboard(preserveContent: true),
    child: switch (_state) {
      DataLoading<HeadAdminDashboardEntity>() => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(
            height: 360,
            child: DashboardLoadingView(
              label: 'Loading administration dashboard…',
            ),
          ),
        ],
      ),
      DataFailure<HeadAdminDashboardEntity>() => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(
            height: 360,
            child: DashboardFailureView(onRetry: () => _loadDashboard()),
          ),
        ],
      ),
      DataSuccess<HeadAdminDashboardEntity>(:final data) => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          DashboardOverviewCard(
            title: 'Cooperative overview',
            metrics: [
              DashboardMetric(
                'Active employees',
                '${data.activeEmployeesCount}',
              ),
              DashboardMetric('Co-op members', '${data.totalCoopMembers}'),
              DashboardMetric('System alerts', '${data.systemAlertsCount}'),
              DashboardMetric('System status', data.systemStatus),
            ],
          ),
          const SizedBox(height: 16),
          AdminGlobalHeader(
            adminName: data.adminName,
            roleTitle: data.roleTitle,
            onProfile: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const HeadAdminProfileScreen(),
              ),
            ),
            onNotifications: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const HeadAdminNotificationsScreen(),
              ),
            ),
          ),
          const SizedBox(height: 16),
          AdminWelcomeBanner(adminName: data.adminName),
          const SizedBox(height: 16),
          PolicySlidingCards(
            sectionTitle: 'CLASECCO 2026 Governance & Employee Policy',
            cards: ClaseccoPolicyDirectory.employeePolicyCards(
              roleTitle: data.roleTitle,
            ),
          ),
          const SizedBox(height: 16),
          AdminMetricsGrid(
            pendingReviewCount: data.pendingReviewCount,
            approvedCount: data.approvedCount,
            inProgressCount: data.inProgressCount,
            completedCount: data.completedCount,
          ),
          const SizedBox(height: 20),
          ReadyForApprovalBanner(
            onTap: () => setState(() => _currentTabIndex = 1),
          ),
          const SizedBox(height: 20),
          AdminWorkflowChecklistCard(checklistItems: data.workflowChecklist),
        ],
      ),
    },
  );
}
