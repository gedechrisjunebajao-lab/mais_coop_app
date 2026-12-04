import '../../domain/entities/cashier_dashboard_entity.dart';
import '../../domain/repositories/cashier_repository.dart';

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mais_coop_app/core/network/api_config.dart';
import 'package:mais_coop_app/core/network/auth_session.dart';

class StagingCashierRepository implements CashierRepository {
  Future<Map<String, String>> _headers() async {
    final preferences = await SharedPreferences.getInstance();
    final token = preferences.getString('auth_access_token');
    if (token == null || token.isEmpty) {
      throw Exception('Cashier authentication required.');
    }
    return {
      'Authorization': 'Bearer $token',
      'Content-Type': 'application/json',
    };
  }

  @override
  Future<List<Map<String, dynamic>>> getApplications() async {
    final headers = await _headers();
    final preferences = await SharedPreferences.getInstance();
    final token = preferences.getString('auth_access_token');
    final isStaging = isStagingSession(
      token,
      preferences.getBool('auth_is_staging'),
    );
    if (isStaging && token == 'staging-token') return const [];
    final path = isStaging ? '/api/staging/loans' : '/api/cooperative/loans';
    final response = await http.get(
      Uri.parse('${ApiConfig.baseUrl}$path'),
      headers: headers,
    );
    if (response.statusCode != 200) {
      throw Exception('Could not load loan applications.');
    }
    final data = jsonDecode(response.body);
    if (data is! List) return const [];
    return data
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  @override
  Future<void> updateApplicationStatus({
    required String loanId,
    required String status,
    String remarks = '',
  }) async {
    final headers = await _headers();
    final preferences = await SharedPreferences.getInstance();
    final isStaging = isStagingSession(
      preferences.getString('auth_access_token'),
      preferences.getBool('auth_is_staging'),
    );
    final path = isStaging
        ? '/api/staging/loans/$loanId/status'
        : '/api/cooperative/loans/$loanId/status';
    final response = await http.patch(
      Uri.parse('${ApiConfig.baseUrl}$path'),
      headers: headers,
      body: jsonEncode({'status': status, 'remarks': remarks}),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Could not update loan application status.');
    }
  }

  @override
  Future<void> releaseLoan({
    required String loanId,
    required double releasedAmount,
    String? nextDueDate,
  }) async {
    final headers = await _headers();
    final preferences = await SharedPreferences.getInstance();
    final token = preferences.getString('auth_access_token');
    final isStaging = isStagingSession(
      token,
      preferences.getBool('auth_is_staging'),
    );
    final path = isStaging
        ? '/api/staging/loans/$loanId/release'
        : '/api/cooperative/loans/$loanId/release';
    final response = await http.post(
      Uri.parse('${ApiConfig.baseUrl}$path'),
      headers: headers,
      body: jsonEncode({
        'releasedAmount': releasedAmount,
        ...?((nextDueDate != null) ? {'nextDueDate': nextDueDate} : null),
      }),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final body = jsonDecode(response.body);
      throw Exception(body['message'] ?? 'Could not release loan.');
    }
  }

  @override
  Future<CashierDashboardEntity> getDashboard() async {
    final preferences = await SharedPreferences.getInstance();
    final token = preferences.getString('auth_access_token');
    if (token == null || token == 'staging-token') {
      return CashierDashboardEntity(
        cashierName: preferences.getString('auth_user_name') ?? 'Riley Santos',
        roleTitle: 'Cashier',
        terminalId: 'T-03',
        liveDrawerTally: 0,
        vaultBalance: 0,
        activeQueueCount: 0,
        pendingReviewCount: 0,
        approvedCount: 0,
        inProgressCount: 0,
        completedCount: 0,
        workflowChecklist: const [],
        activeTransactions: const [],
      );
    }

    try {
      final isStaging = isStagingSession(
        token,
        preferences.getBool('auth_is_staging'),
      );
      final path = isStaging
          ? '/api/staging/dashboard'
          : '/api/cooperative/dashboard';
      final response = await http.get(
        Uri.parse('${ApiConfig.baseUrl}$path'),
        headers: {'Authorization': 'Bearer $token'},
      );
      if (response.statusCode != 200) {
        throw Exception('Could not load database dashboard.');
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final pending = (data['pendingApplications'] as num?)?.toInt() ?? 2;
      return CashierDashboardEntity(
        cashierName: preferences.getString('auth_user_name') ?? 'Riley Santos',
        roleTitle: 'Cashier',
        terminalId: 'T-03',
        liveDrawerTally: isStaging ? 25000 : 0, // 0 in production; only staging mode shows sample values
        vaultBalance: isStaging ? 500000 : 0,   // 0 in production; only staging mode shows sample values
        activeQueueCount: pending,
        pendingReviewCount: pending,
        approvedCount: (data['activeLoans'] as num?)?.toInt() ?? 5,
        inProgressCount: 0,
        completedCount: (data['postedTransactionCount'] as num?)?.toInt() ?? 10,
        workflowChecklist: const [],
        activeTransactions: const [],
      );
    } catch (error) {
      throw Exception('Backend unavailable: $error');
    }
  }
}
