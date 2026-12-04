import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mais_coop_app/app/app.dart';
import 'package:mais_coop_app/app/dependency_injection.dart';
import 'package:mais_coop_app/app/presentation/theme.dart';
import 'package:mais_coop_app/app/router.dart' show performSafeLogout;
import 'package:mais_coop_app/features/accounting_officer/presentation/screens/accounting_dashboard_screen.dart';
import 'package:mais_coop_app/features/bookkeeping_officer/presentation/screens/bookkeeping_dashboard_screen.dart';
import 'package:mais_coop_app/features/cashier/presentation/screens/cashier_dashboard_screen.dart';
import 'package:mais_coop_app/features/head_admin/presentation/screens/head_admin_dashboard_screen.dart';
import 'package:mais_coop_app/features/loan_officer/presentation/screens/loan_officer_dashboard_screen.dart';
import 'package:mais_coop_app/features/member/presentation/screens/member_dashboard_screen.dart';
import 'package:mais_coop_app/features/member/presentation/screens/help_support_screen.dart';
import 'package:mais_coop_app/features/member/presentation/widgets/member_bottom_nav_bar.dart';
import 'package:mais_coop_app/features/member/domain/entities/member_entity.dart';
import 'package:mais_coop_app/features/member/domain/entities/member_workspace_entities.dart';
import 'package:mais_coop_app/features/member/domain/repositories/member_repository.dart';
import 'package:mais_coop_app/features/staging/presentation/screens/staging_portal_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({
      'auth_access_token': 'staging-token',
      'profile_theme': 'dark',
    });
    await setupDependencyInjection();
    sl.unregister<MemberRepository>();
    sl.registerSingleton<MemberRepository>(_WidgetMemberRepository());
  });

  testWidgets('login screen requires database credentials', (tester) async {
    await tester.pumpWidget(const MaisCoopApp());
    await tester.pumpAndSettle();

    expect(find.text('Sign in'), findsNWidgets(2));
    expect(find.byType(TextField), findsNWidgets(2));
    expect(find.text('Email'), findsOneWidget);
    expect(find.text('Password'), findsOneWidget);
    expect(find.text('Choose an account'), findsNothing);
  });

  testWidgets(
    'login opens member registration and registration returns to sign in',
    (tester) async {
      await tester.pumpWidget(const MaisCoopApp());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Create an account'));
      await tester.pumpAndSettle();

      expect(find.text('Create your member account'), findsOneWidget);
      expect(find.text('Full name'), findsOneWidget);
      expect(find.text('Email'), findsOneWidget);
      expect(find.text('Password'), findsOneWidget);

      await tester.tap(find.text('Create account'));
      await tester.pumpAndSettle();
      expect(find.text('Enter your first and last name.'), findsOneWidget);
      expect(find.text('Enter a valid email address.'), findsOneWidget);
      expect(find.text('Use at least 8 characters.'), findsOneWidget);

      await tester.tap(find.text('Already have an account? Sign in'));
      await tester.pumpAndSettle();
      expect(find.text('Create an account'), findsOneWidget);
    },
  );

  testWidgets('portal access renders account list and filters', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: StagingPortalScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Portal Access'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('Member1 MAIS'), findsOneWidget);
    expect(find.text('Jordan Lee'), findsOneWidget);
  });

  testWidgets('staging logout returns to the portal', (tester) async {
    final preferences = sl<SharedPreferences>();
    await preferences.setString('auth_access_token', 'staging-token');
    await preferences.setString('auth_refresh_token', 'staging-refresh-token');
    await preferences.setString('auth_user_id', 'MEM-001');
    await preferences.setString('auth_user_role', 'member');
    await preferences.setString('auth_user_name', 'Test Member');
    await preferences.setBool('auth_is_staging', true);

    final router = _logoutTestRouter();
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();

    expect(find.text('Portal Access'), findsOneWidget);
    expect(preferences.getString('auth_access_token'), isNull);
    expect(preferences.getBool('auth_is_staging'), isNull);
  });

  testWidgets('normal account logout returns to sign in', (tester) async {
    final preferences = sl<SharedPreferences>();
    await preferences.setString('auth_access_token', 'normal-token');
    await preferences.setString('auth_refresh_token', 'normal-refresh-token');
    await preferences.setString('auth_user_id', 'MEM-001');
    await preferences.setString('auth_user_role', 'member');
    await preferences.setString('auth_user_name', 'Test Member');
    await preferences.setBool('auth_is_staging', false);

    final router = _logoutTestRouter();
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.tap(find.text('Log out'));
    await tester.pumpAndSettle();

    expect(find.text('Sign In'), findsOneWidget);
    expect(preferences.getString('auth_access_token'), isNull);
  });

  testWidgets('staging portal screen renders search and filters', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: StagingPortalScreen()));
    await tester.pumpAndSettle();
    expect(find.text('Portal Access'), findsOneWidget);
    expect(find.byType(TextField), findsOneWidget);
  });

  testWidgets('member dashboard opens and displays application history', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: MemberDashboardScreen()));
    await _pumpFrames(tester);

    await tester.tap(
      find.descendant(
        of: find.byType(MemberBottomNavBar),
        matching: find.text('Applications'),
      ),
    );
    await _pumpFrames(tester);

    expect(find.text('Your applications'), findsOneWidget);
  });

  testWidgets('member dashboard opens repayment and more tabs', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: MemberDashboardScreen()));
    await _pumpFrames(tester);

    final navBar = find.byType(MemberBottomNavBar);
    await tester.tap(
      find.descendant(of: navBar, matching: find.text('Repayment')),
    );
    await _pumpFrames(tester);
    expect(find.text('Repayments'), findsOneWidget);
    expect(find.text('Repayments'), findsOneWidget);

    await tester.tap(find.descendant(of: navBar, matching: find.text('More')));
    await _pumpFrames(tester);
    expect(find.text('Preferences & Security'), findsOneWidget);
  });

  testWidgets('help screen FAQ tiles render without ink assertions', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: HelpSupportScreen())),
    );
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });

  testWidgets('outlined button remains finite width in a row', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: Scaffold(
          body: Row(
            children: [
              OutlinedButton(onPressed: () {}, child: const Text('Outlined')),
            ],
          ),
        ),
      ),
    );

    expect(tester.takeException(), isNull);
  });

  testWidgets('member services can navigate to an application', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: MemberDashboardScreen()));
    await _pumpFrames(tester);

    final navBar = find.byType(MemberBottomNavBar);
    await tester.tap(
      find.descendant(of: navBar, matching: find.text('Services')),
    );
    await _pumpFrames(tester);

    expect(find.text('Financial services'), findsOneWidget);
    await tester.tap(find.text('Check eligibility'));
    await _pumpFrames(tester);
    expect(find.text('Eligibility assessment'), findsOneWidget);
  });
}

Future<void> _pumpFrames(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump();
}

class _WidgetMemberRepository implements MemberRepository {
  @override
  Future<MemberEntity> getDashboard() async => const MemberEntity(
    id: 'MEM-WIDGET',
    accountNumber: 'MEM-WIDGET',
    coopName: 'Mais Cooperative',
    fullName: 'Widget Member',
    email: 'member@example.test',
    phoneNumber: '',
    position: 'Member',
    membershipStatus: 'Active',
    shareCapital: 0,
    savingsBalance: 0,
    activeLoanBalance: 0,
    recentActivities: [],
  );

  @override
  Future<List<MemberLoanProduct>> getLoanProducts() async => const [];

  @override
  Future<List<MemberLoanApplication>> getApplications() async => const [];

  @override
  Future<List<MemberRepaymentRecord>> getRepayments() async => const [];

  @override
  Future<MemberEligibilityAssessment> getEligibility() async =>
      const MemberEligibilityAssessment(
        status: 'Pending',
        eligible: null,
        memberId: 'MEM-WIDGET',
        membershipStatus: 'Active',
        accountStatus: 'Active',
        shareCapital: 0,
        outstandingLoanBalance: 0,
        productRequirements: [],
        message: 'No eligibility policy is configured.',
      );

  @override
  Future<MemberLoanApplication> submitApplication({
    required String loanProductId,
    required double requestedAmount,
    required int loanTerm,
    required String loanPurpose,
    Map<String, dynamic> applicationDetails = const {},
    Map<String, dynamic> supportingDocuments = const {},
  }) async => MemberLoanApplication(
    id: 'LOAN-WIDGET',
    productName: 'Widget Loan',
    requestedAmount: requestedAmount,
    approvedAmount: 0,
    remainingBalance: 0,
    loanTerm: loanTerm,
    loanPurpose: loanPurpose,
    applicationDate: DateTime(2026),
    nextDueDate: null,
    status: 'Submitted',
  );

  @override
  Future<Map<String, dynamic>> submitRepayment({
    required String loanId,
    required double amount,
    required String paymentMethod,
    String? idempotencyKey,
  }) async => const {};

  @override
  Future<LoanDetail> getLoanDetail(String loanId) async => throw UnimplementedError();

  @override
  Future<List<RepaymentInstallment>> getLoanSchedule(String loanId) async => const [];

  @override
  Future<List<MemberSummary>> getMembers({String search = ''}) async => const [];

  @override
  Future<Map<String, dynamic>> getMemberDetail(String memberId) async => const {};

  @override
  Future<void> advanceLoanStatus({
    required String loanId,
    required String status,
    String remarks = '',
    double? approvedAmount,
  }) async {}
}

GoRouter _logoutTestRouter() => GoRouter(
  initialLocation: '/dashboard',
  routes: [
    GoRoute(
      path: '/dashboard',
      builder: (context, state) => Scaffold(
        body: TextButton(
          onPressed: () => performSafeLogout(context),
          child: const Text('Log out'),
        ),
      ),
    ),
    GoRoute(
      path: '/portal-access',
      builder: (context, state) => const Scaffold(body: Text('Portal Access')),
    ),
    GoRoute(
      path: '/login',
      builder: (context, state) => const Scaffold(body: Text('Sign In')),
    ),
  ],
);
