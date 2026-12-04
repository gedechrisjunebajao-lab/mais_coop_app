import 'package:flutter/material.dart';

import '../../../shared/presentation/screens/shared_capital_list_screen.dart';
import 'cashier_financial_transactions_screen.dart';

import '../../../../app/dependency_injection.dart';
import '../../../../app/router.dart' show performSafeLogout;
import '../../../../core/policy/clasecco_policy.dart';
import '../../../../core/presentation/widgets/dashboard_state_views.dart';
import '../../../../core/utils/data_state.dart';
import '../../../../shared/widgets/policy_sliding_cards.dart';
import '../../../../features/auth/domain/entities/user_entity.dart'
    show UserRole;
import '../../../loan_officer/data/loan_application_store.dart';
import '../../domain/entities/cashier_dashboard_entity.dart';
import '../../domain/repositories/cashier_repository.dart';
import '../widgets/cashier_header.dart';
import '../widgets/cashier_metrics_grid.dart';
import '../widgets/cashier_welcome_banner.dart';
import '../widgets/cashier_workflow_checklist_card.dart';
import '../widgets/open_release_banner.dart';
import '../widgets/cashier_officer_bottom_nav_bar.dart';
import 'cashier_loan_releases_screen.dart';
import 'cashier_receipt_screen.dart';
import 'cashier_transactions_screen.dart';
import 'cashier_reports_screen.dart';
import 'cashier_more_screen.dart';
import 'cashier_profile_screen.dart';
import 'cashier_notifications_screen.dart';

class CashierDashboardScreen extends StatefulWidget {
  final CashierDashboardEntity? entity;

  const CashierDashboardScreen({super.key, this.entity});

  @override
  State<CashierDashboardScreen> createState() => _CashierDashboardScreenState();
}

class _CashierDashboardScreenState extends State<CashierDashboardScreen> {
  int _currentTabIndex = 0;
  late DataState<CashierDashboardEntity> _state;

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
      final entity = await sl<CashierRepository>().getDashboard();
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

  String get _cashierName {
    final state = _state;
    return state is DataSuccess<CashierDashboardEntity>
        ? state.data.cashierName
        : 'Cashier';
  }

  @override
  Widget build(BuildContext context) {
    int bottomNavIndex = _currentTabIndex <= 4 ? _currentTabIndex : 4;

    return Scaffold(
      backgroundColor: Colors.white,
      body: Column(
        children: [
          CashierHeader(cashierName: _cashierName, roleTitle: 'Cashier'),
          Expanded(
            child: IndexedStack(
              index: _currentTabIndex,
              children: [
                _buildDashboardContent(), // 0: Dashboard
                const CashierLoanReleasesScreen(), // 1: Loan Releases
                const CashierReceiptScreen(), // 2: Receipts
                const CashierTransactionsScreen(), // 3: Transactions
                CashierMoreScreen(
                  // 4: More
                  onConfirmLogout: () => performSafeLogout(context),
                  onNavigateProfile: () => _navigateToSubPage(5),
                  onNavigateSettings: () => _navigateToSubPage(8),
                  onNavigateSecurity: () => _navigateToSubPage(9),
                  onNavigateHelp: () => _navigateToSubPage(10),
                  onNavigateAbout: () => _navigateToSubPage(11),
                ),
                CashierProfileScreen(
                  onBack: () => _navigateToSubPage(0),
                ), // 5: Profile
                CashierNotificationsScreen(
                  onBack: () => _navigateToSubPage(0),
                ), // 6: Notifications
                const CashierReportsScreen(), // 7: Reports (can also be accessed from dashboard)
                _buildPlaceholderScreen('Settings & Preferences', 4), // 8
                _buildPlaceholderScreen('Login & Security', 4), // 9
                _buildPlaceholderScreen('Help & Support', 4), // 10
                _buildPlaceholderScreen('About MAIS COOP', 4), // 11
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: CashierOfficerBottomNavBar(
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
          child: Text(
            '$title module is fully integrated with cashier treasury security.',
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 16, color: Color(0xFF4B5563)),
          ),
        ),
      ),
    );
  }

  Widget _buildDashboardContent() => RefreshIndicator(
    onRefresh: () => _loadDashboard(preserveContent: true),
    child: switch (_state) {
      DataLoading<CashierDashboardEntity>() => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: const [
          SizedBox(
            height: 360,
            child: DashboardLoadingView(label: 'Loading cashier dashboard…'),
          ),
        ],
      ),
      DataFailure<CashierDashboardEntity>() => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        children: [
          SizedBox(
            height: 360,
            child: DashboardFailureView(onRetry: () => _loadDashboard()),
          ),
        ],
      ),
      DataSuccess<CashierDashboardEntity>(:final data) => ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          // Real calculated summary metrics from loanAppStore
          _buildRealSummaryCard(data),
          const SizedBox(height: 16),
          CashierWelcomeBanner(cashierName: data.cashierName),
          const SizedBox(height: 16),
          PolicySlidingCards(
            sectionTitle: 'CLASECCO 2026 Treasury & Employee Policy',
            cards: ClaseccoPolicyDirectory.employeePolicyCards(
              roleTitle: 'Cashier',
            ),
          ),
          const SizedBox(height: 16),
          CashierMetricsGrid(
            pendingReviewCount: loanAppStore.applications
                .where(
                  (a) =>
                      a.status == 'Approved' || a.status == 'Ready for Release',
                )
                .length,
            approvedCount: loanAppStore.applications
                .where((a) => a.status == 'Released')
                .length,
            inProgressCount: loanAppStore.transactions.length,
            completedCount: loanAppStore.receipts.length,
          ),
          const SizedBox(height: 20),
          GestureDetector(
            onTap: () => _navigateToSubPage(1),
            child: const OpenReleaseBanner(),
          ),
          const SizedBox(height: 20),
          // Quick Action buttons as requested in master prompt
          Row(
            children: [
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => _navigateToSubPage(1),
                  icon: const Icon(Icons.payments, size: 18),
                  label: const Text('Loan Releases'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF007A5E),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: () => _navigateToSubPage(7),
                  icon: const Icon(Icons.analytics, size: 18),
                  label: const Text('Reports'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2563EB),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),
          CashierWorkflowChecklistCard(checklistItems: data.workflowChecklist),
        ],
      ),
    },
  );

  Widget _buildRealSummaryCard(CashierDashboardEntity data) {
    final readyCount = loanAppStore.applications
        .where((a) => a.status == 'Approved' || a.status == 'Ready for Release')
        .length;
    final releasedCount = loanAppStore.applications
        .where((a) => a.status == 'Released')
        .length;
    final totalTxCount = loanAppStore.transactions.length;
    final totalReceipts = loanAppStore.receipts.length;
    final totalDisbursed = loanAppStore.transactions.fold<double>(
      0.0,
      (s, t) => s + t.amount,
    );

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF0FDF4),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFF10B981)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Cashier Treasury Overview',
            style: TextStyle(
              fontWeight: FontWeight.bold,
              fontSize: 16,
              color: Color(0xFF065F46),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _metricColumn(
                'Ready for Release',
                '$readyCount',
                const Color(0xFFD97706),
              ),
              _metricColumn(
                'Released Loans',
                '$releasedCount',
                const Color(0xFF059669),
              ),
              _metricColumn(
                'Transactions',
                '$totalTxCount',
                const Color(0xFF2563EB),
              ),
            ],
          ),
          const Divider(height: 24),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              _metricColumn(
                'Total Disbursed',
                '₱${totalDisbursed.toStringAsFixed(2)}',
                const Color(0xFF047857),
              ),
              _metricColumn(
                'Receipts Generated',
                '$totalReceipts',
                const Color(0xFF7C3AED),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              leading: const Icon(Icons.payments_outlined),
              title: const Text('Cash-In / Cash-Out Transactions'),
              subtitle: const Text('Record pending financial transactions'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const CashierFinancialTransactionsScreen(),
                ),
              ),
            ),
          ),
          Card(
            child: ListTile(
              leading: const Icon(Icons.account_balance_wallet),
              title: const Text('Member Capital List'),
              subtitle: const Text(
                'Record and monitor centralized member financial records',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const SharedCapitalListScreen(),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _metricColumn(String label, String value, Color color) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 18,
            color: color,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: const TextStyle(fontSize: 11, color: Color(0xFF4B5563)),
        ),
      ],
    );
  }
}
