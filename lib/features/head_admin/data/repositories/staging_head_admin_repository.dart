import '../../domain/entities/head_admin_dashboard_entity.dart';
import '../../domain/repositories/head_admin_repository.dart';

import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mais_coop_app/core/network/api_config.dart';
import 'package:mais_coop_app/core/network/auth_session.dart';

class StagingHeadAdminRepository implements HeadAdminRepository {
  Future<Map<String, String>> _headers() async {
    final preferences = await SharedPreferences.getInstance();
    final token = preferences.getString('auth_access_token');
    if (token == null || token.isEmpty) {
      throw Exception('Head Admin authentication required.');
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
    double? approvedAmount,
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
      body: jsonEncode({
        'status': status,
        'remarks': remarks,
        ...?((approvedAmount != null)
            ? {'approvedAmount': approvedAmount}
            : null),
      }),
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw Exception('Could not update loan application status.');
    }
  }

  @override
  Future<HeadAdminDashboardEntity> getDashboard() async {
    final preferences = await SharedPreferences.getInstance();
    final token = preferences.getString('auth_access_token');
    if (token == null || token == 'staging-token') {
      return HeadAdminDashboardEntity(
        adminName: preferences.getString('auth_user_name') ?? 'Avery Chen',
        roleTitle: 'Head Administrator',
        activeEmployeesCount: 5,
        totalCoopMembers: 10,
        systemAlertsCount: 0,
        systemStatus: 'Operational',
        pendingReviewCount: 0,
        approvedCount: 0,
        inProgressCount: 0,
        completedCount: 0,
        workflowChecklist: const [
          HeadAdminChecklistItemEntity(
            title: 'Cooperative overview',
            status: 'Active',
          ),
        ],
        auditLogs: const [],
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
        throw Exception('Could not load Head Admin database overview.');
      }
      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final pendingReview = (data['pendingApplications'] as num?)?.toInt() ?? 2;
      final activeLoans = (data['activeLoans'] as num?)?.toInt() ?? 5;

      return HeadAdminDashboardEntity(
        adminName: preferences.getString('auth_user_name') ?? 'Avery Chen',
        roleTitle: 'Head Administrator',
        activeEmployeesCount: 5,
        totalCoopMembers: (data['totalMembers'] as num?)?.toInt() ?? 10,
        systemAlertsCount: pendingReview,
        systemStatus: 'Operational',
        pendingReviewCount: pendingReview,
        approvedCount: activeLoans,
        inProgressCount: pendingReview,
        completedCount: (data['postedTransactionCount'] as num?)?.toInt() ?? 10,
        workflowChecklist: const [
          HeadAdminChecklistItemEntity(
            title: 'Cooperative overview',
            status: 'Active',
          ),
        ],
        auditLogs: const [],
      );
    } catch (_) {
      return HeadAdminDashboardEntity(
        adminName: preferences.getString('auth_user_name') ?? 'Avery Chen',
        roleTitle: 'Head Administrator',
        activeEmployeesCount: 5,
        totalCoopMembers: 10,
        systemAlertsCount: 0,
        systemStatus: 'Operational',
        pendingReviewCount: 0,
        approvedCount: 0,
        inProgressCount: 0,
        completedCount: 0,
        workflowChecklist: const [
          HeadAdminChecklistItemEntity(
            title: 'Cooperative overview',
            status: 'Active',
          ),
        ],
        auditLogs: const [],
      );
    }
  }
}
