import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mais_coop_app/core/navigation/module_definition.dart';
import 'package:mais_coop_app/core/navigation/module_registry.dart';
import 'package:mais_coop_app/core/network/api_exception.dart';
import 'package:mais_coop_app/core/network/coop_api_client.dart';
import 'package:mais_coop_app/features/accounting_officer/data/gltx_repository.dart';
import 'package:mais_coop_app/features/treasury/data/treasury_repository.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({
      'auth_access_token': 'normal-jwt-token',
      'auth_is_staging': false,
      'auth_user_id': 'USR-1',
    });
  });

  test('COCIX (04) and GLTX (05) are enabled in module registry', () {
    final cocix = maisModules.firstWhere((m) => m.code == '04');
    final gltx = maisModules.firstWhere((m) => m.code == '05');
    expect(cocix.source, isNot(ModuleDataSource.unavailable));
    expect(gltx.source, isNot(ModuleDataSource.unavailable));
  });

  test('CoopApiClient blocks staging sessions from normal cooperative endpoints', () async {
    SharedPreferences.setMockInitialValues({
      'auth_access_token': 'staging-jwt-token',
      'auth_is_staging': true,
    });
    final client = CoopApiClient(
      client: MockClient((_) async => http.Response('{}', 200)),
    );
    await expectLater(
      () => client.get('/api/cooperative/accounting/journals'),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'statusCode', 403)),
    );
  });

  test('TreasuryRepository connects to VTX and COCIX endpoints and propagates errors', () async {
    final requests = <String>[];
    final client = CoopApiClient(
      client: MockClient((req) async {
        requests.add('${req.method} ${req.url.path}');
        if (req.url.path == '/api/cooperative/vouchers' && req.method == 'GET') {
          return http.Response(
            jsonEncode([
              {'id': 'TXN-1', 'referenceNumber': 'REF-1', 'amount': 500, 'status': 'Pending'},
            ]),
            200,
          );
        }
        if (req.url.path == '/api/cooperative/vouchers/TXN-1/post') {
          return http.Response(
            jsonEncode({'message': 'Insufficient permissions.'}),
            403,
          );
        }
        if (req.url.path == '/api/cooperative/checks' && req.method == 'POST') {
          return http.Response(
            jsonEncode({'transactionId': 'CHK-1', 'clearingStatus': 'Recorded'}),
            201,
          );
        }
        return http.Response('[]', 200);
      }),
    );

    final repo = TreasuryRepository(apiClient: client);
    final vouchers = await repo.getVouchers();
    expect(vouchers.length, 1);
    expect(vouchers.first['referenceNumber'], 'REF-1');

    await expectLater(
      () => repo.postVoucher('TXN-1'),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'statusCode', 403)),
    );

    final check = await repo.createCheck(
      checkNumber: '10001',
      drawerBank: 'LandBank',
      amount: '250.00',
      memberId: 'MEM-001',
    );
    expect(check['clearingStatus'], 'Recorded');
    expect(requests, contains('POST /api/cooperative/checks'));
  });

  test('GltxRepository connects to M4 endpoints and propagates backend validation', () async {
    final client = CoopApiClient(
      client: MockClient((req) async {
        if (req.url.path == '/api/cooperative/accounting/accounts' && req.method == 'GET') {
          return http.Response(
            jsonEncode([
              {'accountCode': '1010', 'accountName': 'Cash', 'accountType': 'Asset', 'normalBalance': 'Debit'},
            ]),
            200,
          );
        }
        if (req.url.path == '/api/cooperative/accounting/journals' && req.method == 'POST') {
          return http.Response(
            jsonEncode({'journalNumber': 'JRN-2026-0001', 'status': 'Draft'}),
            201,
          );
        }
        if (req.url.path == '/api/cooperative/accounting/journals/JRN-2026-0001/approve') {
          return http.Response(
            jsonEncode({'message': 'Separation of duties violation'}),
            403,
          );
        }
        if (req.url.path == '/api/cooperative/accounting/trial-balance') {
          return http.Response(
            jsonEncode({
              'accountingPeriod': '2026-03',
              'rows': [],
              'grandTotalDebit': 0,
              'grandTotalCredit': 0,
              'isBalanced': true,
            }),
            200,
          );
        }
        return http.Response('{}', 200);
      }),
    );

    final repo = GltxRepository(apiClient: client);
    final accounts = await repo.getAccounts();
    expect(accounts.single['accountCode'], '1010');

    final journal = await repo.createJournal(
      description: 'Test',
      accountingPeriod: '2026-03',
      journalDate: '2026-03-10',
      lines: [
        {'accountCode': '1010', 'debitAmount': '100', 'creditAmount': '0'},
        {'accountCode': '3010', 'debitAmount': '0', 'creditAmount': '100'},
      ],
    );
    expect(journal['status'], 'Draft');

    await expectLater(
      () => repo.approveJournal('JRN-2026-0001'),
      throwsA(isA<ApiException>().having((e) => e.statusCode, 'statusCode', 403)),
    );

    final tb = await repo.getTrialBalance(period: '2026-03');
    expect(tb['isBalanced'], isTrue);
  });
}
