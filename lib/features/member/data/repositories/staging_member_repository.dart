import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:mais_coop_app/core/network/api_config.dart';
import 'package:mais_coop_app/core/network/api_exception.dart';
import 'package:mais_coop_app/core/network/auth_session.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/entities/member_entity.dart';
import '../../domain/entities/member_workspace_entities.dart';
import '../../domain/repositories/member_repository.dart';

class StagingMemberRepository implements MemberRepository {
  @override
  Future<MemberEntity> getDashboard() async {
    final data = _asMap(
      await _request('dashboard', normalPath: '/api/cooperative/dashboard'),
    );
    final member = _asMap(data['member']);
    final transactions =
        (data['recentTransactions'] as List<dynamic>? ?? const [])
            .map(_asMap)
            .toList();
    final shareCapital = _number(data['shareCapital'], 'shareCapital');
    final savingsBalance = _number(data['savingsBalance'], 'savingsBalance');

    return MemberEntity(
      id: _requiredString(member['memberId'], 'member.memberId'),
      accountNumber: _requiredString(member['memberId'], 'member.memberId'),
      coopName: 'Mais Cooperative',
      fullName: _requiredString(member['name'], 'member.name'),
      email: member['email']?.toString() ?? '',
      phoneNumber: member['phoneNumber']?.toString() ?? '',
      position: 'Member',
      membershipStatus: _requiredString(
        member['membershipStatus'],
        'member.membershipStatus',
      ),
      shareCapital: shareCapital,
      savingsBalance: savingsBalance,
      activeLoanBalance: _number(
        data['outstandingLoanBalance'],
        'outstandingLoanBalance',
      ),
      recentActivities: transactions.map((transaction) {
        final type = transaction['transactionType']?.toString() ?? '';
        return PassbookActivityEntity(
          title: type,
          date: transaction['transactionDate']?.toString() ?? '',
          amount: _number(transaction['amount'], 'transaction.amount'),
          isDeduction:
              type.toLowerCase().contains('withdraw') ||
              type.toLowerCase().contains('repayment'),
          status: transaction['status']?.toString() ?? '',
          referenceNumber: transaction['referenceNumber']?.toString() ?? '',
        );
      }).toList(),
    );
  }

  @override
  Future<List<MemberLoanProduct>> getLoanProducts() async {
    final response = await _request(
      'loan-products',
      normalPath: '/api/cooperative/loan-products',
    );
    if (response is! List<dynamic>) {
      throw const FormatException('Loan products response must be a list.');
    }
    return response
        .map((item) => MemberLoanProduct.fromJson(_asMap(item)))
        .toList();
  }

  @override
  Future<List<MemberLoanApplication>> getApplications() async {
    final data = _asMap(
      await _request(
        'applications',
        normalPath: '/api/cooperative/member/applications',
      ),
    );
    return _records(data).map(MemberLoanApplication.fromJson).toList();
  }

  @override
  Future<List<MemberRepaymentRecord>> getRepayments() async {
    final data = _asMap(
      await _request(
        'repayments',
        normalPath: '/api/cooperative/member/repayments',
      ),
    );
    return _records(data).map(MemberRepaymentRecord.fromJson).toList();
  }

  @override
  Future<MemberEligibilityAssessment> getEligibility() async {
    final data = _asMap(
      await _request(
        'eligibility',
        normalPath: '/api/cooperative/member/eligibility',
      ),
    );
    return MemberEligibilityAssessment.fromJson(data);
  }

  @override
  Future<MemberLoanApplication> submitApplication({
    required String loanProductId,
    required double requestedAmount,
    required int loanTerm,
    required String loanPurpose,
    Map<String, dynamic> applicationDetails = const {},
    Map<String, dynamic> supportingDocuments = const {},
  }) async {
    final data = _asMap(
      await _request(
        'applications',
        normalPath: '/api/cooperative/member/applications',
        method: 'POST',
        body: {
          'loanProductId': loanProductId,
          'requestedAmount': requestedAmount,
          'loanTerm': loanTerm,
          'loanPurpose': loanPurpose,
          'applicationDetails': applicationDetails,
          'supportingDocuments': supportingDocuments,
        },
      ),
    );
    return MemberLoanApplication.fromJson(data);
  }

  @override
  Future<Map<String, dynamic>> submitRepayment({
    required String loanId,
    required double amount,
    required String paymentMethod,
    String? idempotencyKey,
  }) async {
    final data = _asMap(
      await _request(
        'repayments',
        normalPath: '/api/cooperative/member/repayments',
        method: 'POST',
        body: {
          'loanId': loanId,
          'amount': amount,
          'paymentMethod': paymentMethod,
          if (idempotencyKey != null && idempotencyKey.trim().isNotEmpty)
            'idempotencyKey': idempotencyKey.trim(),
        },
      ),
    );
    return data;
  }

  @override
  Future<LoanDetail> getLoanDetail(String loanId) async {
    final data = _asMap(
      await _request(
        'loans/$loanId',
        normalPath: '/api/cooperative/loans/$loanId',
      ),
    );
    return LoanDetail.fromJson(data);
  }

  @override
  Future<List<RepaymentInstallment>> getLoanSchedule(String loanId) async {
    final data = _asMap(
      await _request(
        'loans/$loanId/schedule',
        normalPath: '/api/cooperative/loans/$loanId/schedule',
      ),
    );
    final schedules = data['schedules'];
    if (schedules is! List<dynamic>) return const [];
    return schedules
        .map((item) => RepaymentInstallment.fromJson(_asMap(item)))
        .toList();
  }

  @override
  Future<List<MemberSummary>> getMembers({String search = ''}) async {
    final uriPath = search.isEmpty
        ? '/api/cooperative/members'
        : '/api/cooperative/members?search=${Uri.encodeComponent(search)}';
    final data = _asMap(
      await _request(
        'members',
        normalPath: uriPath,
      ),
    );
    return _records(data).map(MemberSummary.fromJson).toList();
  }

  @override
  Future<Map<String, dynamic>> getMemberDetail(String memberId) async {
    return _asMap(
      await _request(
        'members/$memberId',
        normalPath: '/api/cooperative/members/$memberId',
      ),
    );
  }

  @override
  Future<void> advanceLoanStatus({
    required String loanId,
    required String status,
    String remarks = '',
    double? approvedAmount,
  }) async {
    final body = <String, dynamic>{
      'status': status,
      'remarks': remarks,
      if (approvedAmount != null) ...{'approvedAmount': approvedAmount},
    };
    await _request(
      'loans/$loanId/status',
      method: 'PATCH',
      normalPath: '/api/cooperative/loans/$loanId/status',
      body: body,
    );
  }

  Future<dynamic> _request(
    String endpoint, {
    required String normalPath,
    String method = 'GET',
    Map<String, dynamic>? body,
  }) async {
    final preferences = await SharedPreferences.getInstance();
    final token = preferences.getString('auth_access_token');
    if (token == null || token.trim().isEmpty) {
      throw const ApiException(401, 'Staging member authentication required.');
    }

    final isStaging = isStagingSession(
      token,
      preferences.getBool('auth_is_staging'),
    );
    final path = isStaging ? '/api/staging/member/$endpoint' : normalPath;
    final uri = Uri.parse('${ApiConfig.baseUrl}$path');
    final headers = {
      'Content-Type': 'application/json',
      'Authorization': 'Bearer $token',
    };
    final response = method == 'POST'
        ? await http.post(uri, headers: headers, body: jsonEncode(body))
        : await http.get(uri, headers: headers);

    if (response.statusCode < 200 || response.statusCode >= 300) {
      var message = 'Member data could not be loaded.';
      try {
        final decoded = _asMap(jsonDecode(response.body));
        message = decoded['message']?.toString() ?? message;
      } on FormatException {
        message = response.body.isNotEmpty ? response.body : message;
      }
      throw ApiException(response.statusCode, message);
    }
    if (response.body.isEmpty) return null;
    return jsonDecode(response.body);
  }

  List<Map<String, dynamic>> _records(Map<String, dynamic> data) {
    final records = data['records'];
    if (records is! List<dynamic>) {
      throw const FormatException(
        'Member records response must contain a list.',
      );
    }
    return records.map(_asMap).toList();
  }

  Map<String, dynamic> _asMap(dynamic value) {
    if (value is Map<String, dynamic>) return value;
    if (value is Map) return Map<String, dynamic>.from(value);
    throw const FormatException('Expected an object in member API response.');
  }

  String _requiredString(dynamic value, String field) {
    final text = value?.toString().trim() ?? '';
    if (text.isEmpty) {
      throw FormatException('Member API response is missing $field.');
    }
    return text;
  }

  double _number(dynamic value, String field) {
    if (value is num) return value.toDouble();
    final parsed = double.tryParse(value?.toString() ?? '');
    if (parsed == null || !parsed.isFinite) {
      throw FormatException('Member API response has invalid $field.');
    }
    return parsed;
  }
}
