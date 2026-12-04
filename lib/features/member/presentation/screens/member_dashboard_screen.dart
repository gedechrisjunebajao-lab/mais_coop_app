import 'package:flutter/material.dart';

import '../../../../app/dependency_injection.dart';
import '../../../../app/router.dart' show performSafeLogout;
import '../../../../core/network/api_exception.dart';
import '../../../../core/policy/clasecco_policy.dart';
import '../../../../core/presentation/widgets/dashboard_state_views.dart';
import '../../../../core/utils/data_state.dart';
import '../../../../shared/widgets/policy_sliding_cards.dart';
import '../../domain/entities/member_entity.dart';
import '../../domain/repositories/member_repository.dart';
import 'about_screen.dart';
import 'check_eligibility_screen.dart';
import 'help_support_screen.dart';
import 'language_screen.dart';
import 'member_application_screen.dart';
import 'member_more_screen.dart';
import 'member_notifications_screen.dart';
import 'member_profile_screen.dart';
import 'member_repayment_screen.dart';
import 'member_services_screen.dart';
import 'settings_privacy_screen.dart';
import '../widgets/member_bottom_nav_bar.dart';
import '../widgets/member_header.dart';
import '../widgets/member_hero_card.dart';
import '../widgets/member_quick_actions.dart';
import '../widgets/recent_activity_card.dart';

class MemberDashboardScreen extends StatefulWidget {
  final MemberEntity? member;

  const MemberDashboardScreen({super.key, this.member});

  @override
  State<MemberDashboardScreen> createState() => _MemberDashboardScreenState();
}

class _MemberDashboardScreenState extends State<MemberDashboardScreen> {
  int _currentTabIndex = 0;
  int _repaymentRefreshToken = 0;
  late DataState<MemberEntity> _state;

  @override
  void initState() {
    super.initState();
    final member = widget.member;
    _state = member == null ? const DataLoading() : DataSuccess(member);
    if (member == null) {
      _loadDashboard();
    }
  }

  Future<void> _loadDashboard({bool preserveContent = false}) async {
    if (!preserveContent && mounted) {
      setState(() => _state = const DataLoading());
    }
    try {
      final member = await sl<MemberRepository>().getDashboard();
      if (mounted) {
        setState(() => _state = DataSuccess(member));
      }
    } catch (error) {
      if (mounted) {
        setState(() => _state = DataFailure(error));
        if (error is ApiException && error.statusCode == 401) {
          await performSafeLogout(context);
        }
      }
    }
  }

  void _setCurrentTab(int index) {
    if (_currentTabIndex != index || index == 3) {
      setState(() {
        _currentTabIndex = index;
        if (index == 3) _repaymentRefreshToken++;
      });
    }
    if (index == 0) _loadDashboard(preserveContent: true);
  }

  void _onTabTapped(int index) => _setCurrentTab(index);

  void _toggleProfile() {
    _setCurrentTab(_currentTabIndex == 5 ? 0 : 5);
  }

  void _toggleNotifications() {
    _setCurrentTab(_currentTabIndex == 6 ? 0 : 6);
  }

  void _navigateToSubPage(int subPageIndex) {
    _setCurrentTab(subPageIndex);
  }

  @override
  Widget build(BuildContext context) {
    final member = switch (_state) {
      DataSuccess<MemberEntity>(:final data) => data,
      _ => widget.member,
    };

    // Bottom nav bar index (0-4 for main tabs; 4 for More when on sub-pages or profile/notifs)
    int bottomNavIndex = _currentTabIndex <= 4 ? _currentTabIndex : 4;

    return Scaffold(
      backgroundColor: Colors.white,
      body: Column(
        children: [
          MemberHeader(
            memberName: member?.fullName ?? 'Member',
            roleName: member?.position ?? 'Member',
            onProfileToggle: _toggleProfile,
            onNotificationToggle: _toggleNotifications,
          ),
          Expanded(
            child: IndexedStack(
              index: _currentTabIndex,
              children: [
                _buildDashboardContent(), // 0: Home
                MemberServicesScreen(
                  // 1: Services
                  onTabSelected: (index) {
                    _setCurrentTab(index);
                  },
                ),
                const MemberApplicationScreen(), // 2: Application
                MemberRepaymentScreen(
                  isActive: _currentTabIndex == 3,
                  refreshToken: _repaymentRefreshToken,
                ), // 3: Repayment
                MemberMoreScreen(
                  // 4: More
                  member: member,
                  onConfirmLogout: () => performSafeLogout(context),
                  onNavigateSettings: () => _navigateToSubPage(7),
                  onNavigateLanguage: () => _navigateToSubPage(8),
                  onNavigateHelp: () => _navigateToSubPage(9),
                  onNavigateAbout: () => _navigateToSubPage(10),
                ),
                MemberProfileScreen(member: member), // 5: Profile
                const MemberNotificationsScreen(), // 6: Notifications
                SettingsPrivacyScreen(
                  onBack: () => _navigateToSubPage(4),
                ), // 7: Settings
                LanguageScreen(
                  onBack: () => _navigateToSubPage(4),
                ), // 8: Language
                HelpSupportScreen(
                  onBack: () => _navigateToSubPage(4),
                ), // 9: Help & Support
                AboutScreen(onBack: () => _navigateToSubPage(4)), // 10: About
              ],
            ),
          ),
        ],
      ),
      bottomNavigationBar: MemberBottomNavBar(
        selectedIndex: bottomNavIndex,
        onItemTapped: _onTabTapped,
      ),
    );
  }

  Widget _buildDashboardContent() => SafeArea(
    top: false,
    child: RefreshIndicator(
      onRefresh: () => _loadDashboard(preserveContent: true),
      child: switch (_state) {
        DataLoading<MemberEntity>() => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: const [
            SizedBox(
              height: 360,
              child: DashboardLoadingView(label: 'Loading member account…'),
            ),
          ],
        ),
        DataFailure<MemberEntity>() => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          children: [
            SizedBox(
              height: 360,
              child: DashboardFailureView(onRetry: _loadDashboard),
            ),
          ],
        ),
        DataSuccess<MemberEntity>(:final data) => ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.only(bottom: 16),
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  PolicySlidingCards(
                    height: 175,
                    leadingCard: MemberHeroCard(member: data),
                    cards: ClaseccoPolicyDirectory.memberPolicyCards(
                      savingsBalance: data.savingsBalance,
                      shareCapital: data.shareCapital,
                    ),
                  ),
                  const SizedBox(height: 16),
                  DashboardOverviewCard(
                    title: 'Member account',
                    metrics: [
                      DashboardMetric('Account number', data.accountNumber),
                      DashboardMetric(
                        'Membership status',
                        data.membershipStatus,
                      ),
                      DashboardMetric(
                        'Share capital',
                        _formatCurrency(data.shareCapital),
                      ),
                      DashboardMetric(
                        'Savings balance',
                        _formatCurrency(data.savingsBalance),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  MemberQuickActions(
                    onApplyLoan: () {
                      _setCurrentTab(1);
                    },
                    onApplication: () {
                      _setCurrentTab(2);
                    },
                    onRepayment: () {
                      _setCurrentTab(3);
                    },
                    onEligibility: () async {
                      final targetTab = await Navigator.push<int>(
                        context,
                        MaterialPageRoute(
                          builder: (_) => const CheckEligibilityScreen(),
                        ),
                      );
                      if (targetTab != null && mounted) {
                        _setCurrentTab(targetTab);
                      }
                    },
                  ),
                  const SizedBox(height: 20),
                  RecentActivityCard(activities: data.recentActivities),
                ],
              ),
            ),
          ],
        ),
      },
    ),
  );

  String _formatCurrency(double amount) => '₱${amount.toStringAsFixed(2)}';
}
