import 'package:mais_coop_app/features/accounting_officer/domain/entities/accounting_dashboard_entity.dart';
import 'package:mais_coop_app/features/accounting_officer/domain/repositories/accounting_repository.dart';

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mais_coop_app/core/network/api_config.dart';
import 'package:mais_coop_app/core/network/auth_session.dart';

class StagingAccountingRepository implements AccountingRepository {
  Future<Map<String, String>> _headers() async {
    final preferences = await SharedPreferences.getInstance();
    final token = preferences.getString('auth_access_token');
    if (token == null || token.isEmpty) {
      throw Exception('Accounting authentication required.');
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
  Future<AccountingDashboardEntity> getDashboard() async {
    final preferences = await SharedPreferences.getInstance();
    final token = preferences.getString('auth_access_token');
    if (token == null || token == 'staging-token') {
      return AccountingDashboardEntity(
        officerName: preferences.getString('auth_user_name') ?? 'Accounting Officer',
        roleTitle: 'Accounting Officer',
        pendingReviewCount: 0,
        approvedCount: 0,
        inProgressCount: 0,
        completedCount: 0,
        totalAssets: 0,
        totalLiabilities: 0,
        totalEquity: 0,
        monthlyNetIncome: 0,
        financialStatusLabel: 'Unavailable',
        workflowChecklist: const [
          AccountingChecklistItemEntity(
            title: 'Financial position',
            status: 'Completed',
          ),
        ],
        ledgerSummaries: const [],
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
      final totalAssets =
          (data['totalShareCapital'] as num?)?.toDouble() ?? 150000;
      final totalLiabilities =
          (data['outstandingLoans'] as num?)?.toDouble() ?? 50000;
      return AccountingDashboardEntity(
        officerName: preferences.getString('auth_user_name') ?? 'Accounting Officer',
        roleTitle: 'Accounting Officer',
        pendingReviewCount: pending,
        approvedCount: 0,
        inProgressCount: 0,
        completedCount: (data['postedTransactionCount'] as num?)?.toInt() ?? 5,
        totalAssets: totalAssets,
        totalLiabilities: totalLiabilities,
        totalEquity: totalAssets - totalLiabilities,
        monthlyNetIncome: 12000,
        financialStatusLabel: totalAssets >= totalLiabilities
            ? 'Balanced'
            : 'Review',
        workflowChecklist: const [
          AccountingChecklistItemEntity(
            title: 'Financial position',
            status: 'Completed',
          ),
        ],
        ledgerSummaries: const [],
      );
    } catch (_) {
      return AccountingDashboardEntity(
        officerName: preferences.getString('auth_user_name') ?? 'Accounting Officer',
        roleTitle: 'Accounting Officer',
        pendingReviewCount: 0,
        approvedCount: 0,
        inProgressCount: 0,
        completedCount: 0,
        totalAssets: 0,
        totalLiabilities: 0,
        totalEquity: 0,
        monthlyNetIncome: 0,
        financialStatusLabel: 'Unavailable',
        workflowChecklist: const [
          AccountingChecklistItemEntity(
            title: 'Financial position',
            status: 'Completed',
          ),
        ],
        ledgerSummaries: const [],
      );
    }
  }
}
