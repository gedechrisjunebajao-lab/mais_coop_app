import '../../domain/entities/bookkeeping_dashboard_entity.dart';
import '../../domain/repositories/bookkeeping_repository.dart';

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mais_coop_app/core/network/api_config.dart';
import 'package:mais_coop_app/core/network/auth_session.dart';

class StagingBookkeepingRepository implements BookkeepingRepository {
  Future<Map<String, String>> _headers() async {
    final preferences = await SharedPreferences.getInstance();
    final token = preferences.getString('auth_access_token');
    if (token == null || token.isEmpty) {
      throw Exception('Bookkeeping authentication required.');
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
  Future<BookkeepingDashboardEntity> getDashboard() async {
    final preferences = await SharedPreferences.getInstance();
    final token = preferences.getString('auth_access_token');
    if (token == null || token == 'staging-token') {
      return BookkeepingDashboardEntity(
        bookkeeperName:
            preferences.getString('auth_user_name') ?? 'Bookkeeping Officer',
        roleTitle: 'Bookkeeping Officer',
        pendingPostingsCount: 0,
        verifiedJournalEntriesCount: 0,
        dailyTransactionTotal: 0,
        pendingReviewCount: 0,
        approvedCount: 0,
        inProgressCount: 0,
        completedCount: 0,
        workflowChecklist: const [
          BookkeepingChecklistItemEntity(
            title: 'Pending postings',
            status: 'Pending',
          ),
        ],
        unpostedTransactions: const [],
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
      return BookkeepingDashboardEntity(
        bookkeeperName:
            preferences.getString('auth_user_name') ?? 'Bookkeeping Officer',
        roleTitle: 'Bookkeeping Officer',
        pendingPostingsCount: pending,
        verifiedJournalEntriesCount:
            (data['postedTransactionCount'] as num?)?.toInt() ?? 5,
        dailyTransactionTotal: 10000,
        pendingReviewCount: pending,
        approvedCount: (data['postedTransactionCount'] as num?)?.toInt() ?? 5,
        inProgressCount: 0,
        completedCount: (data['postedTransactionCount'] as num?)?.toInt() ?? 5,
        workflowChecklist: const [
          BookkeepingChecklistItemEntity(
            title: 'Pending postings',
            status: 'Pending',
          ),
        ],
        unpostedTransactions: const [],
      );
    } catch (_) {
      return BookkeepingDashboardEntity(
        bookkeeperName:
            preferences.getString('auth_user_name') ?? 'Bookkeeping Officer',
        roleTitle: 'Bookkeeping Officer',
        pendingPostingsCount: 0,
        verifiedJournalEntriesCount: 0,
        dailyTransactionTotal: 0,
        pendingReviewCount: 0,
        approvedCount: 0,
        inProgressCount: 0,
        completedCount: 0,
        workflowChecklist: const [
          BookkeepingChecklistItemEntity(
            title: 'Pending postings',
            status: 'Pending',
          ),
        ],
        unpostedTransactions: const [],
      );
    }
  }
}
