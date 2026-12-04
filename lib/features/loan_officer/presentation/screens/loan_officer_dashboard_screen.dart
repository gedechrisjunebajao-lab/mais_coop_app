import 'package:flutter/material.dart';
import '../../../shared/presentation/screens/shared_capital_list_screen.dart';

import '../../../../app/dependency_injection.dart';
import '../../../../app/router.dart' show performSafeLogout;
import '../../../../core/policy/clasecco_policy.dart';
import '../../../../core/presentation/widgets/dashboard_state_views.dart';
import '../../../../core/utils/data_state.dart';
import '../../../../shared/widgets/policy_sliding_cards.dart';
import '../../../../features/auth/domain/entities/user_entity.dart' show UserRole;
import '../../data/loan_application_store.dart';
import '../../domain/entities/loan_officer_dashboard_entity.dart';
import '../../domain/repositories/loan_officer_repository.dart';
import '../widgets/access_queue_banner.dart';
import '../widgets/loan_metrics_grid.dart';
import '../widgets/loan_officer_bottom_nav_bar.dart';
import '../widgets/officer_header.dart';
import '../widgets/officer_welcome_banner.dart';
import '../widgets/review_workflow_checklist_card.dart';
import 'loan_officer_request_screen.dart';
import 'loan_officer_record_screen.dart';
import 'loan_officer_reports_screen.dart';
import 'loan_officer_more_screen.dart';
import 'loan_officer_profile_screen.dart';
import 'loan_officer_notifications_screen.dart';

class LoanOfficerDashboardScreen extends StatefulWidget {
  final LoanOfficerDashboardEntity? entity;

  const LoanOfficerDashboardScreen({super.key, this.entity});

  @override
  State<LoanOfficerDashboardScreen> createState() =>
      _LoanOfficerDashboardScreenState();
}

class _LoanOfficerDashboardScreenState
    extends State<LoanOfficerDashboardScreen> {
  int _currentTabIndex = 0;
  late DataState<LoanOfficerDashboardEntity> _state;

  @override
  void initState() {
    super.initState();
    final entity = widget.entity;
    _state = entity == null ? const DataLoading() : DataSuccess(entity);
    if (entity == null) {
      _loadDashboard();
    }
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
      final entity = await sl<LoanOfficerRepository>().getDashboard();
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

  @override
  Widget build(BuildContext context) {
    int bottomNavIndex = _currentTabIndex <= 4 ? _currentTabIndex : 4;

    return Scaffold(
      backgroundColor: Colors.white,
      body: Column(
        children: [
          OfficerHeader(
            officerName: 'Jordan Lee',
            roleTitle: 'Loan Officer',
            onProfileToggle: () => _navigateToSubPage(5),
            onNotificationToggle: () => _navigateToSubPage(6),
          ),
          Expanded(
            child: IndexedStack(
              index: _currentTabIndex,
              children: [
                _buildDashboardContent(), // 0: Dashboard
                const LoanOfficerRequestScreen(), // 1: Request
                const LoanOfficerRecordScreen(), // 2: Record
                const LoanOfficerReportsScreen(), // 3: Reports
                LoanOfficerMoreScreen( // 4: More
                  onConfirmLogout: () => performSafeLogout(context),
                  onNavigateProfile: () => _navigateToSubPage(5),
                  onNavigateSettings: () => _navigateToSubPage(7),
                  onNavigateSecurity: () => _navigateToSubPage(8),
                  onNavigateHelp: () => _navigateToSubPage(9),
                  onNavigateAbout: () => _navigateToSubPage(10),
                ),
                LoanOfficerProfileScreen(onBack: () => _navigateToSubPage(0)), // 5: Profile
                LoanOfficerNotificationsScreen(onBack: () => _navigateToSubPage(0)), // 6: Notifications
                _buildPlaceholderScreen('Settings & Privacy', 4), // 7
                _buildPlaceholderScreen('Login & Security', 4), // 8
                _buildPlaceholderScreen('Help & Support', 4), // 9
                _buildPlaceholderScreen('About MAIS COOP', 4), // 10
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: LoanOfficerBottomNavBar(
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
              const Icon(Icons.construction, size: 48, color: Color(0xFF2A7C13)),
              const SizedBox(height: 16),
              Text(
                title,
                style: const TextStyle(fontFamily: 'Outfit', fontSize: 20, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              const Text(
                'This section is fully integrated with cooperative account preferences and security standards.',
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
    final pendingCount = loanAppStore.applications.where((a) => a.status == 'Pending Review').length;
    final approvedCount = loanAppStore.applications.where((a) => a.status == 'Recommended' || a.status == 'Eligible').length;
    final inProgressCount = loanAppStore.applications.where((a) => a.status == 'Under Review' || a.status == 'Incomplete').length;
    final completedCount = loanAppStore.applications.where((a) => a.status == 'Recommended').length;

    return RefreshIndicator(
      onRefresh: () => _loadDashboard(preserveContent: true),
      child: switch (_state) {
        DataLoading<LoanOfficerDashboardEntity>() => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(
              height: 360,
              child: DashboardLoadingView(label: 'Loading loan officer dashboard…'),
            ),
          ],
        ),
        DataFailure<LoanOfficerDashboardEntity>() => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(
              height: 360,
              child: DashboardFailureView(onRetry: () => _loadDashboard()),
            ),
          ],
        ),
        DataSuccess<LoanOfficerDashboardEntity>(:final data) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.all(16),
          children: [
            DashboardOverviewCard(
              title: 'Loan portfolio (Live Sync)',
              metrics: [
                DashboardMetric('Pending review', '$pendingCount'),
                DashboardMetric('Eligible / Approved', '$approvedCount'),
                DashboardMetric('In progress', '$inProgressCount'),
                DashboardMetric('Completed', '$completedCount'),
                DashboardMetric('Officer', data.officerName),
              ],
            ),
            const SizedBox(height: 16),
            const OfficerWelcomeBanner(officerName: 'Jordan Lee'),
            const SizedBox(height: 16),
            PolicySlidingCards(
              sectionTitle: 'CLASECCO 2026 Employee & Credit Policy',
              cards: ClaseccoPolicyDirectory.employeePolicyCards(
                roleTitle: 'Loan Officer',
              ),
            ),
            const SizedBox(height: 16),
            LoanMetricsGrid(
              pendingReviewCount: pendingCount,
              approvedCount: approvedCount,
              inProgressCount: inProgressCount,
              completedCount: completedCount,
            ),
            const SizedBox(height: 20),
            GestureDetector(
              onTap: () => _onTabTapped(1), // Switch to Request tab
              child: const AccessQueueBanner(),
            ),
            const SizedBox(height: 20),
            Card(
              child: ListTile(
                leading: const Icon(Icons.account_balance_wallet),
                title: const Text('Member Capital List'),
                subtitle: const Text('View centralized share capital, savings, and loan standing'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(
                    builder: (_) => const SharedCapitalListScreen(),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            const ReviewWorkflowChecklistCard(
              checklistItems: [
                WorkflowChecklistItemEntity(title: 'Review new loan applications', status: 'In progress'),
                WorkflowChecklistItemEntity(title: 'Verify supporting documents & eligibility', status: 'Pending'),
                WorkflowChecklistItemEntity(title: 'Submit weekly loan portfolio report', status: 'Completed'),
              ],
            ),
          ],
        ),
      },
    );
  }
}
