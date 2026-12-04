import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mais_coop_app/core/network/api_exception.dart';
import 'package:mais_coop_app/core/network/coop_api_client.dart';
import 'package:mais_coop_app/features/auth/domain/entities/user_entity.dart';
import 'package:mais_coop_app/features/loans/data/lpat_repository.dart';
import 'package:mais_coop_app/features/loans/presentation/screens/lpat_workspace_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test('LpatRepository routes normal and staging sessions to their respective endpoints', () async {
    final paths = <String>[];
    final client = CoopApiClient(
      client: MockClient((req) async {
        paths.add(req.url.path);
        return http.Response(
          jsonEncode({
            'asOf': '2026-06-15T00:00:00Z',
            'portfolioSummary': {'activeLoanCount': 2},
            'filteredSummary': {'loanCount': 2},
            'loans': [],
            'pagination': {'page': 1, 'limit': 25, 'total': 0, 'totalPages': 1, 'hasMore': false},
          }),
          200,
        );
      }),
    );

    SharedPreferences.setMockInitialValues({
      'auth_access_token': 'normal-jwt',
      'auth_is_staging': false,
    });
    final repo = LpatRepository(apiClient: client);
    await repo.getPortfolio(status: 'Active');
    expect(paths.last, '/api/cooperative/lpat/portfolio');

    SharedPreferences.setMockInitialValues({
      'auth_access_token': 'staging-jwt',
      'auth_is_staging': true,
    });
    await repo.getPortfolio();
    expect(paths.last, '/api/staging/lpat/portfolio');
  });

  test('LpatRepository propagates 403 unauthorized error without fake data', () async {
    SharedPreferences.setMockInitialValues({
      'auth_access_token': 'normal-jwt',
      'auth_is_staging': false,
    });
    final client = CoopApiClient(
      client: MockClient((_) async => http.Response(
            jsonEncode({'message': 'Insufficient permissions.'}),
            403,
          )),
    );
    final repo = LpatRepository(apiClient: client);
    await expectLater(
      () => repo.getPortfolio(),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'statusCode', 403)),
    );
  });

  testWidgets('LpatWorkspaceScreen renders portfolio-wide KPIs distinct from filtered loan list', (tester) async {
    SharedPreferences.setMockInitialValues({
      'auth_access_token': 'normal-jwt',
      'auth_is_staging': false,
    });
    final client = CoopApiClient(
      client: MockClient((_) async => http.Response(
            jsonEncode({
              'asOf': '2026-06-15T00:00:00Z',
              'portfolioSummary': {
                'scope': 'portfolio-wide',
                'activeLoanCount': 4,
                'totalReleasedPrincipal': 50000,
                'totalOutstandingBalance': 32000,
                'approvedVsReleased': {
                  'approvedCount': 5,
                  'releasedCount': 4,
                  'pendingReleaseCount': 1,
                  'pendingReleaseAmount': 10000,
                },
                'par': {
                  'overdueLoanCount': 1,
                  'parBalance': 8000,
                  'overdueInstallmentAmount': 2500,
                  'parRatioPercent': 25,
                },
                'collectionPerformance': {
                  'totalScheduledAmount': 20000,
                  'totalPaidAmount': 18000,
                  'collectionRatePercent': 90,
                },
              },
              'filteredSummary': {
                'scope': 'filtered',
                'loanCount': 1,
                'totalReleasedAmount': 10000,
                'totalOutstandingBalance': 8000,
                'byStatus': [
                  {'status': 'Overdue', 'count': 1},
                ],
                'byProduct': [
                  {'productId': 'p1', 'productName': 'Short Term Loan', 'count': 1},
                ],
              },
              'loans': [
                {
                  'loanId': 'LN-101',
                  'memberId': 'MEM-1',
                  'memberName': 'Ana Cruz',
                  'productName': 'Short Term Loan',
                  'status': 'Overdue',
                  'remainingBalance': 8000,
                },
              ],
              'pagination': {'page': 1, 'limit': 20, 'total': 1, 'totalPages': 1, 'hasMore': false},
            }),
            200,
          )),
    );

    await tester.pumpWidget(
      MaterialApp(
        home: LpatWorkspaceScreen(
          repository: LpatRepository(apiClient: client),
          roleOverride: UserRole.loanOfficer,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Portfolio-Wide Exposure (Unfiltered)'), findsOneWidget);
    expect(find.text('4'), findsOneWidget);
    expect(find.text('90.00%'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.textContaining('Filtered Scope: 1 loans'),
      300,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.textContaining('Filtered Scope: 1 loans'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('LN-101 · Ana Cruz'),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('LN-101 · Ana Cruz'), findsOneWidget);
  });

  testWidgets('LpatWorkspaceScreen denies unauthorized role (IT Admin)', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: LpatWorkspaceScreen(
          repository: LpatRepository(),
          roleOverride: UserRole.itAdmin,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.textContaining('do not have permission'), findsOneWidget);
  });
}
