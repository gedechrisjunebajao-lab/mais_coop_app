import 'package:flutter/material.dart';
import '../../../shared/presentation/screens/shared_capital_list_screen.dart';

import '../../../../app/dependency_injection.dart';
import '../../../../app/router.dart' show performSafeLogout;
import '../../../../core/policy/clasecco_policy.dart';
import '../../../../core/presentation/widgets/dashboard_state_views.dart';
import '../../../../core/utils/data_state.dart';
import '../../../../shared/widgets/policy_sliding_cards.dart';
import '../../../../features/auth/domain/entities/user_entity.dart'
    show UserRole;
import '../../../loan_officer/data/loan_application_store.dart';
import '../../domain/entities/accounting_dashboard_entity.dart';
import '../../domain/repositories/accounting_repository.dart';
import '../widgets/accounting_header.dart';
import '../widgets/accounting_metrics_grid.dart';
import '../widgets/accounting_welcome_banner.dart';
import '../widgets/accounting_workflow_checklist_card.dart';
import '../widgets/open_verification_banner.dart';
import '../widgets/accounting_officer_bottom_nav_bar.dart';
import 'accounting_verification_screen.dart';
import 'accounting_record_screen.dart';
import 'accounting_reports_screen.dart';
import 'accounting_more_screen.dart';
import 'accounting_profile_screen.dart';
import 'accounting_notifications_screen.dart';

class AccountingDashboardScreen extends StatefulWidget {
  final AccountingDashboardEntity? entity;

  const AccountingDashboardScreen({super.key, this.entity});

  @override
  State<AccountingDashboardScreen> createState() =>
      _AccountingDashboardScreenState();
}

class _AccountingDashboardScreenState extends State<AccountingDashboardScreen> {
  int _currentTabIndex = 0;
  late DataState<AccountingDashboardEntity> _state;

  @override
  void initState() {
    super.initState();
    final entity = widget.entity;
    _state = entity == null ? const DataLoading() : DataSuccess(entity);
    if (entity == null) _loadDashboard();
    loanAppStore.addListener(_onStoreChanged);
  }

  @override
  void dispose() {
    loanAppStore.removeListener(_onStoreChanged);
    super.dispose();
  }

  void _onStoreChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _loadDashboard({bool preserveContent = false}) async {
    if (!preserveContent && mounted) {
      setState(() => _state = const DataLoading());
    }
    try {
      final entity = await sl<AccountingRepository>().getDashboard();
      if (mounted) setState(() => _state = DataSuccess(entity));
    } catch (error) {
      if (mounted) setState(() => _state = DataFailure(error));
    }
  }

  void _onTabTapped(int index) {
    if (_currentTabIndex != index) {
      setState(() => _currentTabIndex = index);
    }
  }

  void _navigateToSubPage(int subPageIndex) {
    setState(() => _currentTabIndex = subPageIndex);
  }

  String get _officerName {
    final state = _state;
    return state is DataSuccess<AccountingDashboardEntity>
        ? state.data.officerName
        : 'Accounting Officer';
  }

  @override
  Widget build(BuildContext context) {
    int bottomNavIndex = _currentTabIndex <= 4 ? _currentTabIndex : 4;

    return Scaffold(
      backgroundColor: Colors.white,
      body: Column(
        children: [
          AccountingHeader(
            officerName: _officerName,
            roleTitle: 'Accounting Officer',
            onProfileToggle: () {
              if (_currentTabIndex == 5) {
                _navigateToSubPage(0);
              } else {
                _navigateToSubPage(5);
              }
            },
            onNotificationToggle: () {
              if (_currentTabIndex == 6) {
                _navigateToSubPage(0);
              } else {
                _navigateToSubPage(6);
              }
            },
          ),
          Expanded(
            child: IndexedStack(
              index: _currentTabIndex,
              children: [
                _buildDashboardContent(), // 0: Dashboard
                const AccountingVerificationScreen(), // 1: Verification
                const AccountingRecordScreen(), // 2: Records
                const AccountingReportsScreen(), // 3: Reports
                AccountingMoreScreen( // 4: More
                  onConfirmLogout: () => performSafeLogout(context),
                  onNavigateProfile: () => _navigateToSubPage(5),
                  onNavigateSettings: () => _navigateToSubPage(7),
                  onNavigateSecurity: () => _navigateToSubPage(8),
                  onNavigateHelp: () => _navigateToSubPage(9),
                  onNavigateAbout: () => _navigateToSubPage(10),
                ),
                AccountingProfileScreen(onBack: () => _navigateToSubPage(0)), // 5: Profile
                AccountingNotificationsScreen(onBack: () => _navigateToSubPage(0)), // 6: Notifications
                _buildPlaceholderScreen('Settings & Privacy', 4), // 7
                _buildPlaceholderScreen('Login & Security', 4), // 8
                _buildPlaceholderScreen('Help & Support', 4), // 9
                _buildPlaceholderScreen('About MAIS COOP', 4), // 10
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: AccountingOfficerBottomNavBar(
        selectedIndex: bottomNavIndex,
        onItemTapped: _onTabTapped,
      ),
    );
  }

  Widget _buildPlaceholderScreen(String title, int returnTab) {
    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => _navigateToSubPage(returnTab),
        ),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.construction, size: 48, color: Color(0xFF007A5E)),
              const SizedBox(height: 16),
              Text(
                title,
                style: const TextStyle(fontFamily: 'Outfit', fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                'This accounting management section is fully integrated with cooperative financial protocols.',
                textAlign: TextAlign.center,
                style: TextStyle(color: Color(0xFF70796D)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDashboardContent() {
    final pendingReviewCount = loanAppStore.applications.where((a) => a.status == 'Recommended' || a.status == 'Under Review' || a.status == 'Pending Review').length;
    final approvedCount = loanAppStore.applications.where((a) => a.status == 'Verified' || a.status == 'Completed').length;
    final inProgressCount = loanAppStore.applications.where((a) => a.status == 'Discrepancy Found').length;
    final completedCount = loanAppStore.applications.where((a) => a.status == 'Rejected' || a.status == 'Returned').length;

    return RefreshIndicator(
      onRefresh: () => _loadDashboard(preserveContent: true),
      child: switch (_state) {
        DataLoading<AccountingDashboardEntity>() => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(
              height: 360,
              child: DashboardLoadingView(
                label: 'Loading accounting dashboard…',
              ),
            ),
          ],
        ),
        DataFailure<AccountingDashboardEntity>() => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(
              height: 360,
              child: DashboardFailureView(onRetry: () => _loadDashboard()),
            ),
          ],
        ),
        DataSuccess<AccountingDashboardEntity>(:final data) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            DashboardOverviewCard(
              title: 'Accounting verification & Ledger',
              metrics: [
                DashboardMetric('Pending verification', '$pendingReviewCount'),
                DashboardMetric('Verified records', '$approvedCount'),
                DashboardMetric('Discrepancies', '$inProgressCount'),
                DashboardMetric('Returned / Rejected', '$completedCount'),
                DashboardMetric('Accounting Officer', data.officerName),
              ],
            ),
            const SizedBox(height: 16),
            AccountingWelcomeBanner(officerName: data.officerName),
            const SizedBox(height: 16),
            PolicySlidingCards(
              sectionTitle: 'CLASECCO 2026 Employee & Operations Policy',
              cards: ClaseccoPolicyDirectory.employeePolicyCards(
                roleTitle: 'Accounting Officer',
              ),
            ),
            const SizedBox(height: 16),
            AccountingMetricsGrid(
              pendingReviewCount: pendingReviewCount > 0 ? pendingReviewCount : data.pendingReviewCount,
              approvedCount: approvedCount > 0 ? approvedCount : data.approvedCount,
              inProgressCount: inProgressCount > 0 ? inProgressCount : data.inProgressCount,
              completedCount: completedCount > 0 ? completedCount : data.completedCount,
            ),
            const SizedBox(height: 20),
            GestureDetector(
              onTap: () => _onTabTapped(1), // Open Verification tab
              child: const OpenVerificationBanner(),
            ),
            const SizedBox(height: 20),
            Card(
              child: ListTile(
                leading: const Icon(Icons.account_balance_wallet),
                title: const Text('Member Capital List'),
                subtitle: const Text('Verify centralized member capital and financial standing'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SharedCapitalListScreen(),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            AccountingWorkflowChecklistCard(
              checklistItems: data.workflowChecklist,
            ),
          ],
        ),
      },
    );
  }
}
