import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mais_coop_app/app/dependency_injection.dart';
import 'package:mais_coop_app/core/policy/clasecco_policy.dart';
import 'package:mais_coop_app/features/employee/domain/entities/employee_dashboard_entity.dart';
import 'package:mais_coop_app/features/employee/presentation/screens/employee_dashboard_screen.dart';
import 'package:mais_coop_app/features/member/domain/entities/member_entity.dart';
import 'package:mais_coop_app/features/member/domain/entities/member_workspace_entities.dart';
import 'package:mais_coop_app/features/member/domain/repositories/member_repository.dart';
import 'package:mais_coop_app/features/member/presentation/screens/check_eligibility_screen.dart';
import 'package:mais_coop_app/features/member/presentation/screens/loan_application_step1_screen.dart';
import 'package:mais_coop_app/features/member/presentation/screens/member_application_screen.dart';
import 'package:mais_coop_app/features/member/presentation/screens/member_dashboard_screen.dart';
import 'package:mais_coop_app/features/member/presentation/screens/member_repayment_screen.dart';
import 'package:mais_coop_app/features/member/presentation/widgets/member_bottom_nav_bar.dart';
import 'package:mais_coop_app/shared/widgets/policy_sliding_cards.dart';

void main() {
  late _FakeMemberRepository repository;

  setUp(() async {
    await sl.reset();
    repository = _FakeMemberRepository();
    sl.registerSingleton<MemberRepository>(repository);
  });

  tearDown(() async {
    await sl.reset();
  });

  test('repayment API parsing retains installment and loan balances', () {
    final record = MemberRepaymentRecord.fromJson({
      'id': 'schedule-1',
      'type': 'schedule',
      'loanId': 'LOAN-100',
      'date': '2026-04-15T00:00:00.000Z',
      'principalAmount': 500,
      'interestAmount': 0,
      'amount': 500,
      'originalLoanAmount': 1000,
      'loanRemainingBalance': 1000,
      'totalRepaymentAmount': 1000,
      'installmentNumber': 1,
      'installmentCount': 2,
      'paidAmount': 0,
      'remainingAmount': 500,
      'status': 'Pending',
      'referenceNumber': '',
      'paymentMethod': '',
    });

    expect(record.installmentNumber, 1);
    expect(record.installmentCount, 2);
    expect(record.originalLoanAmount, 1000);
    expect(record.loanRemainingBalance, 1000);
    expect(record.totalRepaymentAmount, 1000);
  });

  testWidgets('applications show member-scoped backend status and details', (
    tester,
  ) async {
    repository.applications = [
      MemberLoanApplication(
        id: 'LOAN-100',
        productName: 'Short-term Loan',
        requestedAmount: 12000,
        approvedAmount: 0,
        remainingBalance: 0,
        loanTerm: 6,
        loanPurpose: 'School expenses',
        applicationDate: DateTime(2026, 3, 10),
        nextDueDate: null,
        status: 'Submitted',
      ),
    ];

    await tester.pumpWidget(const MaterialApp(home: MemberApplicationScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Short-term Loan'), findsOneWidget);
    expect(find.textContaining('Status: Submitted'), findsOneWidget);
    await tester.tap(find.textContaining('LOAN-100'));
    await tester.pumpAndSettle();
    expect(find.text('School expenses'), findsOneWidget);
  });

  testWidgets(
    'repayments render backend records without a simulated pay action',
    (tester) async {
      repository.repayments = [
        MemberRepaymentRecord(
          id: 'schedule-1',
          type: 'schedule',
          loanId: 'LOAN-100',
          date: DateTime(2026, 4, 15),
          principalAmount: 1500,
          interestAmount: 50,
          amount: 1550,
          originalLoanAmount: 3000,
          loanRemainingBalance: 3000,
          totalRepaymentAmount: 3100,
          installmentNumber: 1,
          installmentCount: 2,
          paidAmount: 0,
          remainingAmount: 1550,
          status: 'Pending',
          referenceNumber: '',
          paymentMethod: '',
        ),
      ];

      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: MemberRepaymentScreen())),
      );
      await tester.pumpAndSettle();

      expect(find.text('Installment 1 of 2'), findsOneWidget);
      expect(find.text('Original loan amount'), findsOneWidget);
      expect(find.text('Remaining loan balance'), findsOneWidget);
      expect(find.text('Total repayment'), findsOneWidget);
      expect(find.text('Installment amount'), findsOneWidget);
      expect(find.text('₱1550.00'), findsNWidgets(2));
      expect(find.text('Pay Early / Advance'), findsNothing);
    },
  );

  testWidgets('repayment data reloads whenever its tab is opened', (
    tester,
  ) async {
    repository.repayments = [repository._scheduleRecord(amount: 500)];
    await tester.pumpWidget(const MaterialApp(home: MemberDashboardScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(repository.repaymentRequests, 0);

    final navBar = find.byType(MemberBottomNavBar);
    await tester.tap(
      find.descendant(of: navBar, matching: find.text('Repayment')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(repository.repaymentRequests, 1);
    expect(find.text('₱500.00'), findsNWidgets(2));

    await tester.tap(find.descendant(of: navBar, matching: find.text('More')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    repository.repayments = [repository._scheduleRecord(amount: 750)];
    await tester.tap(
      find.descendant(of: navBar, matching: find.text('Repayment')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(repository.repaymentRequests, 2);
    expect(find.text('₱750.00'), findsNWidgets(2));
  });

  testWidgets('member account reloads when returning to its dashboard tab', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: MemberDashboardScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    expect(repository.dashboardRequests, 1);
    expect(find.text('₱0.00'), findsOneWidget);

    final navBar = find.byType(MemberBottomNavBar);
    await tester.tap(find.descendant(of: navBar, matching: find.text('More')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    repository.dashboardLoanBalance = 2400;
    await tester.tap(
      find.descendant(of: navBar, matching: find.text('Loan Status')),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(repository.dashboardRequests, 2);
    expect(find.text('₱2,400.00'), findsOneWidget);
  });

  testWidgets(
    'eligibility remains pending when no authoritative policy exists',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: CheckEligibilityScreen()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Assessment: Pending'), findsOneWidget);
      expect(find.textContaining('policy confirmation'), findsOneWidget);
      expect(find.textContaining('Monthly salary'), findsNothing);
      expect(find.textContaining('Eligible'), findsNothing);
    },
  );

  test('CLASECCO loan calculator matches policy & spreadsheets', () {
    final longTerm = ClaseccoLoanCalculator.computeLoan(
      productName: 'Long Term Loan',
      loanAmount: 150000,
      termMonths: 36,
    );
    expect(longTerm.totalInterest, 54000.0);
    expect(longTerm.principalPerMonth, 4166.67);
    expect(longTerm.interestPerMonth, 1500.0);
    expect(longTerm.totalPayablePerMonth, 5866.67);
    expect(longTerm.notarialFee, 200.0);
    expect(longTerm.serviceFee, 4500.0);

    final shortTerm = ClaseccoLoanCalculator.computeLoan(
      productName: 'Short Term Loan',
      loanAmount: 20000,
      termMonths: 3,
    );
    expect(shortTerm.totalInterest, 1800.0);
    expect(shortTerm.totalPayableAmount, 21800.0);
    expect(shortTerm.netProceeds, 18700.0);

    final bonus = ClaseccoLoanCalculator.computeLoan(
      productName: 'Employees Benefits Loan',
      loanAmount: 15000,
      termMonths: 1,
    );
    expect(bonus.rule.upfrontInterest, isTrue);
    expect(bonus.totalInterest, 300.0);
    expect(bonus.totalDeduction, 1300.0);
    expect(bonus.netProceeds, 13700.0);
    expect(bonus.totalPayableAmount, 15000.0);
  });

  testWidgets('member and employee dashboards show sliding policy cards', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: MemberDashboardScreen()));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    expect(find.byType(PolicySlidingCards), findsOneWidget);
    await tester.drag(find.byType(PageView), const Offset(-400, 0));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Death & Hospitalization Aid'), findsOneWidget);

    await tester.pumpWidget(
      const MaterialApp(
        home: EmployeeDashboardScreen(
          entity: EmployeeDashboardEntity(
            employeeName: 'Jordan Lee',
            roleTitle: 'Loan Officer',
            pendingTasksCount: 2,
            completedTasksCount: 5,
            tasks: [],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('CLASECCO 2026 Employee & Operations Policy'), findsOneWidget);
    expect(find.text('Internal Controls & Treasury'), findsOneWidget);
    await tester.drag(find.byType(PageView), const Offset(-400, 0));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Roles, Benefits & 5-Day SIL'), findsOneWidget);
  });

  testWidgets('repayment sheet retains selection and sends idempotency key', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    repository.applications = [
      MemberLoanApplication(
        id: 'LOAN-ACTIVE',
        productName: 'Short Term Loan',
        requestedAmount: 1000,
        approvedAmount: 1000,
        releasedAmount: 1000,
        remainingBalance: 1000,
        loanTerm: 3,
        loanPurpose: 'Working capital',
        applicationDate: DateTime(2026, 1, 10),
        nextDueDate: DateTime(2026, 2, 10),
        releaseDate: DateTime(2026, 1, 12),
        status: 'Active',
      ),
    ];
    repository.repayments = [
      repository._scheduleRecord(amount: 500, loanId: 'LOAN-ACTIVE'),
      MemberRepaymentRecord(
        id: 'TXN-PENDING-1',
        type: 'payment',
        loanId: 'LOAN-ACTIVE',
        date: DateTime(2026, 2, 1),
        principalAmount: 0,
        interestAmount: 0,
        amount: 200,
        paidAmount: 200,
        remainingAmount: null,
        status: 'Pending',
        referenceNumber: 'RCP-1',
        paymentMethod: 'Cash',
      ),
    ];

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: MemberRepaymentScreen())),
    );
    await tester.pumpAndSettle();

    // Available payable = 1000 - 200 pending = 800
    expect(find.text('₱800.00'), findsWidgets);

    await tester.tap(find.text('Choose repayment'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Scheduled payment'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Selected: Scheduled payment'), findsOneWidget);

    await tester.tap(find.text('Submit for processing'));
    await tester.pumpAndSettle();

    expect(repository.submittedRepaymentLoanId, 'LOAN-ACTIVE');
    expect(repository.submittedRepaymentAmount, 500);
    expect(repository.submittedIdempotencyKey, isNotNull);
    expect(repository.submittedIdempotencyKey, startsWith('rep_'));
  });

  testWidgets('loan application submits selected product and entered details', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(
      MaterialApp(home: LoanApplicationStep1Screen(product: _product)),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byKey(const Key('requested_amount')), '500');
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('loan_purpose')),
      'Medical expenses',
    );
    await tester.enterText(
      find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.labelText == 'Active membership',
      ),
      'Active',
    );
    await tester.tap(find.text('Review'));
    await tester.pumpAndSettle();
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byWidgetPredicate(
        (widget) =>
            widget is TextField &&
            widget.decoration?.labelText == 'Co-Maker 1 Full Name',
      ),
      'Juan Dela Cruz',
    );
    await tester.drag(find.byType(ListView), const Offset(0, -300));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Confirm & submit'));
    await tester.pumpAndSettle();

    expect(repository.submittedProductId, _product.id);
    expect(repository.submittedAmount, 500);
    expect(repository.submittedPurpose, 'Medical expenses');
    expect(find.text('Application submitted'), findsOneWidget);
    expect(find.text('Reference: LOAN-NEW'), findsOneWidget);
  });
}

const _product = MemberLoanProduct(
  id: 'product-1',
  name: 'Short-term Loan',
  minimumAmount: 100,
  maximumAmount: 1000,
  interestRate: 0.015,
  maximumTermMonths: 12,
  shareCapitalMultiplier: 3,
  eligibilityRequirements: ['Active membership'],
);

class _FakeMemberRepository implements MemberRepository {
  List<MemberLoanApplication> applications = const [];
  List<MemberRepaymentRecord> repayments = const [];
  int repaymentRequests = 0;
  int dashboardRequests = 0;
  double dashboardLoanBalance = 0;
  String? submittedProductId;
  double? submittedAmount;
  String? submittedPurpose;
  String? submittedRepaymentLoanId;
  double? submittedRepaymentAmount;
  String? submittedIdempotencyKey;

  @override
  Future<MemberEntity> getDashboard() async {
    dashboardRequests++;
    return MemberEntity(
      id: 'MEM-100',
      accountNumber: 'MEM-100',
      coopName: 'Mais Cooperative',
      fullName: 'Test Member',
      email: 'member@example.test',
      phoneNumber: '',
      position: 'Member',
      membershipStatus: 'Active',
      shareCapital: 1000,
      savingsBalance: 2000,
      activeLoanBalance: dashboardLoanBalance,
      recentActivities: const [],
    );
  }

  @override
  Future<List<MemberLoanProduct>> getLoanProducts() async => const [_product];

  @override
  Future<List<MemberLoanApplication>> getApplications() async => applications;

  @override
  Future<List<MemberRepaymentRecord>> getRepayments() async {
    repaymentRequests++;
    return repayments;
  }

  @override
  Future<MemberEligibilityAssessment> getEligibility() async =>
      const MemberEligibilityAssessment(
        status: 'Pending',
        eligible: null,
        memberId: 'MEM-100',
        membershipStatus: 'Active',
        accountStatus: 'Active',
        shareCapital: 1000,
        outstandingLoanBalance: 0,
        productRequirements: [
          MemberProductRequirements(
            productName: 'Short-term Loan',
            requirements: ['Active membership'],
          ),
        ],
        message: 'Eligibility rules conflict across existing sources. Cooperative policy confirmation is required before an eligible or not-eligible decision can be made.',
      );

  @override
  Future<MemberLoanApplication> submitApplication({
    required String loanProductId,
    required double requestedAmount,
    required int loanTerm,
    required String loanPurpose,
    Map<String, dynamic> applicationDetails = const {},
    Map<String, dynamic> supportingDocuments = const {},
  }) async {
    submittedProductId = loanProductId;
    submittedAmount = requestedAmount;
    submittedPurpose = loanPurpose;
    return MemberLoanApplication(
      id: 'LOAN-NEW',
      productName: 'Short-term Loan',
      requestedAmount: requestedAmount,
      approvedAmount: 0,
      remainingBalance: 0,
      loanTerm: loanTerm,
      loanPurpose: loanPurpose,
      applicationDate: DateTime(2026, 3, 10),
      nextDueDate: null,
      status: 'Submitted',
    );
  }

  MemberRepaymentRecord _scheduleRecord({
    required double amount,
    String loanId = 'LOAN-100',
  }) =>
      MemberRepaymentRecord(
        id: 'schedule-$amount',
        type: 'schedule',
        loanId: loanId,
        date: DateTime(2026, 4, 15),
        principalAmount: amount,
        interestAmount: 0,
        amount: amount,
        originalLoanAmount: amount * 2,
        loanRemainingBalance: amount * 2,
        totalRepaymentAmount: amount * 2,
        installmentNumber: 1,
        installmentCount: 2,
        paidAmount: 0,
        remainingAmount: amount,
        status: 'Pending',
        referenceNumber: '',
        paymentMethod: '',
      );

  @override
  Future<Map<String, dynamic>> submitRepayment({
    required String loanId,
    required double amount,
    required String paymentMethod,
    String? idempotencyKey,
  }) async {
    submittedRepaymentLoanId = loanId;
    submittedRepaymentAmount = amount;
    submittedIdempotencyKey = idempotencyKey;
    return {
      'id': 'TXN-NEW',
      'referenceNumber': 'RCP-NEW',
      'loanId': loanId,
      'amount': amount,
      'status': 'Pending',
    };
  }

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
