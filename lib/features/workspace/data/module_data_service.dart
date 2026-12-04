import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/formatting/display_format.dart';
import '../../../core/network/api_config.dart';
import '../../../core/network/auth_session.dart';
import '../../../core/navigation/module_definition.dart';
import 'module_models.dart';

/// Reads module landing data from the existing cooperative API.
///
/// Nothing is calculated or invented on the device. When an endpoint does not
/// exist, the module reports that its service is unavailable instead of
/// displaying sample balances.
class ModuleDataService {
  const ModuleDataService();

  Future<ModuleSnapshot> load(
    ModuleDefinition module, {
    String search = '',
    int limit = 100,
  }) async {
    if (module.source == ModuleDataSource.unavailable) {
      return ModuleSnapshot.unavailable(
        module.unavailableReason ?? 'This module service is not available yet.',
      );
    }

    final session = await _readSession();

    switch (module.source) {
      case ModuleDataSource.capital:
        return _loadCapital(module, session, search: search, limit: limit);
      case ModuleDataSource.transactions:
        return _loadTransactions(module, session);
      case ModuleDataSource.loans:
        return _loadLoans(module, session);
      case ModuleDataSource.dashboard:
        return _loadDashboardOnly(module, session);
      case ModuleDataSource.unavailable:
        return ModuleSnapshot.unavailable(
          module.unavailableReason ??
              'This module service is not available yet.',
        );
    }
  }

  Future<ModuleSnapshot> _loadCapital(
    ModuleDefinition module,
    _ModuleSession session, {
    required String search,
    required int limit,
  }) async {
    if (session.isStaging) {
      return ModuleSnapshot.unavailable(
        'Member capital records are not exposed by the staging API. Sign in '
        'to the cooperative environment to review them.',
      );
    }
    final query = Uri(
      queryParameters: {
        'page': '1',
        'limit': '$limit',
        if (search.trim().isNotEmpty) 'search': search.trim(),
      },
    ).query;
    final payload = await _getJson('/api/cooperative/capital?$query', session);
    final dashboard = await _dashboardOrEmpty(session);
    final rawRecords = payload is Map<String, dynamic>
        ? (payload['records'] as List?) ?? const []
        : const [];
    return ModuleSnapshot(
      kpis: _capitalKpis(dashboard),
      records: rawRecords
          .whereType<Map>()
          .map((item) => _capitalRecord(Map<String, dynamic>.from(item)))
          .toList(),
      retrievedAt: DateTime.now(),
      dataNote: module.dataNote,
    );
  }

  Future<ModuleSnapshot> _loadTransactions(
    ModuleDefinition module,
    _ModuleSession session,
  ) async {
    if (session.isStaging) {
      return ModuleSnapshot.unavailable(
        'The staging API does not expose the transaction register. Sign in to '
        'the cooperative environment to review cash transactions.',
      );
    }
    final payload = await _getJson('/api/cooperative/transactions', session);
    final dashboard = await _dashboardOrEmpty(session);
    final rawRecords = payload is List ? payload : const [];
    return ModuleSnapshot(
      kpis: _treasuryKpis(dashboard),
      records: rawRecords
          .whereType<Map>()
          .map((item) => _transactionRecord(Map<String, dynamic>.from(item)))
          .toList(),
      retrievedAt: DateTime.now(),
      dataNote: module.dataNote,
    );
  }

  Future<ModuleSnapshot> _loadLoans(
    ModuleDefinition module,
    _ModuleSession session,
  ) async {
    final path = session.isStaging
        ? '/api/staging/loans'
        : '/api/cooperative/loans';
    final payload = await _getJson(path, session);
    final dashboard = await _dashboardOrEmpty(session);
    final rawRecords = payload is List ? payload : const [];
    final loans = rawRecords
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .where((item) => _includeLoan(module.code, item))
        .map(_loanRecord)
        .toList();
    return ModuleSnapshot(
      kpis: _loanKpis(dashboard),
      records: loans,
      retrievedAt: DateTime.now(),
      dataNote: module.dataNote,
    );
  }

  Future<ModuleSnapshot> _loadDashboardOnly(
    ModuleDefinition module,
    _ModuleSession session,
  ) async {
    final dashboard = await _getJson(_path(session, '/dashboard'), session);
    return ModuleSnapshot(
      kpis: _executiveKpis(
        dashboard is Map<String, dynamic>
            ? dashboard
            : Map<String, dynamic>.from(dashboard as Map),
      ),
      records: const [],
      retrievedAt: DateTime.now(),
      dataNote: module.dataNote,
    );
  }

  bool _includeLoan(String moduleCode, Map<String, dynamic> loan) {
    final status = _text(loan['status']);
    return switch (moduleCode) {
      '07' => status == 'Active' || status == 'Overdue',
      '08' => const {
        'Active',
        'Overdue',
        'For Release',
        'Released',
      }.contains(status),
      '11' => status == 'Active' || status == 'Overdue',
      _ => true,
    };
  }

  List<ModuleKpi> _capitalKpis(Map<String, dynamic> dashboard) {
    final kpis = <ModuleKpi>[];
    _addCount(kpis, dashboard, 'totalMembers', 'Members');
    _addMoney(kpis, dashboard, 'totalShareCapital', 'Share capital');
    _addMoney(kpis, dashboard, 'totalSavings', 'Savings');
    _addMoney(kpis, dashboard, 'outstandingLoans', 'Outstanding loans');
    return kpis;
  }

  List<ModuleKpi> _treasuryKpis(Map<String, dynamic> dashboard) {
    final kpis = <ModuleKpi>[];
    _addCount(kpis, dashboard, 'postedTransactionCount', 'Posted transactions');
    _addMoney(kpis, dashboard, 'totalRepayments', 'Total repayments');
    _addCount(kpis, dashboard, 'activeLoans', 'Active loans');
    _addMoney(kpis, dashboard, 'outstandingLoans', 'Outstanding loans');
    return kpis;
  }

  List<ModuleKpi> _loanKpis(Map<String, dynamic> dashboard) {
    final kpis = <ModuleKpi>[];
    _addCount(kpis, dashboard, 'activeLoans', 'Active loans');
    _addCount(kpis, dashboard, 'pendingApplications', 'Pending applications');
    _addMoney(kpis, dashboard, 'outstandingLoans', 'Outstanding loans');
    _addCount(kpis, dashboard, 'totalMembers', 'Members');
    return kpis;
  }

  List<ModuleKpi> _executiveKpis(Map<String, dynamic> dashboard) {
    final kpis = <ModuleKpi>[];
    _addCount(kpis, dashboard, 'totalMembers', 'Members');
    _addMoney(kpis, dashboard, 'totalShareCapital', 'Share capital');
    _addMoney(kpis, dashboard, 'totalSavings', 'Savings');
    _addMoney(kpis, dashboard, 'outstandingLoans', 'Outstanding loans');
    _addCount(kpis, dashboard, 'activeLoans', 'Active loans');
    _addCount(kpis, dashboard, 'pendingApplications', 'Pending applications');
    return kpis;
  }

  void _addCount(
    List<ModuleKpi> kpis,
    Map<String, dynamic> data,
    String key,
    String label,
  ) {
    final value = _number(data[key]);
    if (value != null) {
      kpis.add(ModuleKpi(label: label, value: formatCount(value)));
    }
  }

  void _addMoney(
    List<ModuleKpi> kpis,
    Map<String, dynamic> data,
    String key,
    String label,
  ) {
    final value = _number(data[key]);
    if (value != null) {
      kpis.add(ModuleKpi(label: label, value: formatMoney(value)));
    }
  }

  ModuleRecord _capitalRecord(Map<String, dynamic> json) {
    final memberId = _text(json['memberId']);
    final memberName = _text(json['memberName'], 'Member');
    final shareCapital = _number(json['shareCapital']);
    final lastTransaction = _date(json['lastTransactionAt']);
    return ModuleRecord(
      id: memberId.isEmpty ? memberName : memberId,
      title: memberName,
      subtitle: memberId.isEmpty ? 'Member record' : 'Member $memberId',
      amountLabel: 'Share capital',
      amountValue: shareCapital,
      amountDisplay: formatMoney(shareCapital),
      status: _nullIfEmpty(_text(json['accountStatus'])),
      dateDisplay: formatDate(lastTransaction),
      dateValue: lastTransaction,
      fields: {
        'Member number': memberId.isEmpty ? 'Not set' : memberId,
        'Membership status': _text(json['membershipStatus'], 'Not set'),
        'Account status': _text(json['accountStatus'], 'Not set'),
        'Share capital': formatMoney(_number(json['shareCapital'])),
        'Savings balance': formatMoney(_number(json['savingsBalance'])),
        'Total contributions': formatMoney(_number(json['totalContributions'])),
        'Active loan balance': formatMoney(_number(json['activeLoanBalance'])),
        'Outstanding loan balance': formatMoney(
          _number(json['outstandingLoanBalance']),
        ),
        'Total repayments': formatMoney(_number(json['totalRepayments'])),
        'Last transaction': formatDate(lastTransaction),
      },
    );
  }

  ModuleRecord _transactionRecord(Map<String, dynamic> json) {
    final reference = _text(json['referenceNumber']);
    final transactionId = _text(json['transactionId']);
    final type = _text(json['transactionType'], 'Transaction');
    final memberId = _text(json['memberId']);
    final method = _text(json['paymentMethod']);
    final status = _text(json['status']);
    final amount = _number(json['amount']);
    final transactionDate = _date(json['transactionDate']);
    return ModuleRecord(
      id: transactionId.isEmpty ? reference : transactionId,
      title: type,
      subtitle: [
        if (memberId.isNotEmpty) 'Member $memberId',
        if (method.isNotEmpty) method,
      ].join(' · '),
      amountLabel: 'Amount',
      amountValue: amount,
      amountDisplay: formatMoney(amount),
      status: _nullIfEmpty(status),
      dateDisplay: formatDate(transactionDate),
      dateValue: transactionDate,
      fields: {
        'Transaction ID': transactionId.isEmpty ? 'Not set' : transactionId,
        'Reference number': reference.isEmpty ? 'Not set' : reference,
        'Member': memberId.isEmpty ? 'Not set' : memberId,
        'Transaction type': type,
        'Category': _text(json['category'], 'Not set'),
        'Amount': formatMoney(amount),
        'Payment method': method.isEmpty ? 'Not set' : method,
        'Description': _text(json['description'], 'Not set'),
        'Status': status.isEmpty ? 'Not set' : status,
        'Transaction date': formatDate(transactionDate),
        'Posted at': formatDateTime(_date(json['postedAt'])),
        'Created by role': _text(json['createdByRole'], 'Not set'),
      },
    );
  }

  ModuleRecord _loanRecord(Map<String, dynamic> json) {
    final loanId = _text(json['loanId']);
    final memberName = _memberName(json['userId']);
    final productName = _productName(json['loanProductId']);
    final term = _number(json['loanTerm']);
    final remaining = _number(json['remainingBalance']);
    final released = _number(json['releasedAmount']);
    final approved = _number(json['approvedAmount']);
    final status = _text(json['status']);
    final nextDue = _date(json['nextDueDate']);
    final applicationDate = _date(json['applicationDate']);
    final releaseDate = _date(json['releaseDate']);
    return ModuleRecord(
      id: loanId.isEmpty ? memberName : loanId,
      title: memberName.isEmpty
          ? (loanId.isEmpty ? 'Loan' : loanId)
          : memberName,
      subtitle: [
        if (productName.isNotEmpty) productName,
        if (loanId.isNotEmpty) 'Loan $loanId',
        if (term != null) '${formatCount(term)} months',
      ].join(' · '),
      amountLabel: 'Remaining balance',
      amountValue: remaining,
      amountDisplay: formatMoney(remaining),
      status: _nullIfEmpty(status),
      dateDisplay: formatDate(nextDue ?? applicationDate),
      dateValue: nextDue ?? applicationDate,
      fields: {
        'Loan ID': loanId.isEmpty ? 'Not set' : loanId,
        'Member': memberName.isEmpty ? 'Not set' : memberName,
        'Loan product': productName.isEmpty ? 'Not set' : productName,
        'Requested amount': formatMoney(_number(json['requestedAmount'])),
        'Approved amount': formatMoney(approved),
        'Released amount': formatMoney(released),
        'Remaining balance': formatMoney(remaining),
        'Loan term': term == null ? 'Not set' : '${formatCount(term)} months',
        'Purpose': _text(json['loanPurpose'], 'Not set'),
        'Status': status.isEmpty ? 'Not set' : status,
        'Application date': formatDate(applicationDate),
        'Release date': formatDate(releaseDate),
        'Next due date': formatDate(nextDue),
        'Return reason': _text(json['returnReason'], 'Not set'),
      },
    );
  }

  String _memberName(dynamic value) {
    if (value is! Map) return '';
    final parts = [
      value['firstName'],
      value['middleName'],
      value['lastName'],
    ].where((part) => part != null && part.toString().trim().isNotEmpty);
    return parts.join(' ');
  }

  String _productName(dynamic value) {
    if (value is! Map) return '';
    return _text(value['name']);
  }

  Future<Map<String, dynamic>> _dashboardOrEmpty(_ModuleSession session) async {
    try {
      final payload = await _getJson(_path(session, '/dashboard'), session);
      if (payload is Map<String, dynamic>) return payload;
      if (payload is Map) return Map<String, dynamic>.from(payload);
    } on ModuleDataException {
      // A module can still show its records when the summary endpoint fails.
    }
    return const {};
  }

  String _path(_ModuleSession session, String suffix) {
    return session.isStaging
        ? '/api/staging$suffix'
        : '/api/cooperative$suffix';
  }

  Future<_ModuleSession> _readSession() async {
    final preferences = await SharedPreferences.getInstance();
    final token = preferences.getString('auth_access_token');
    if (token == null || token.isEmpty) {
      throw const ModuleDataException(
        'Your session has expired. Sign in again to continue.',
      );
    }
    return _ModuleSession(
      token: token,
      isStaging: isStagingSession(
        token,
        preferences.getBool('auth_is_staging'),
      ),
    );
  }

  Future<dynamic> _getJson(String path, _ModuleSession session) async {
    late final http.Response response;
    try {
      response = await http
          .get(
            Uri.parse('${ApiConfig.baseUrl}$path'),
            headers: {'Authorization': 'Bearer ${session.token}'},
          )
          .timeout(const Duration(seconds: 12));
    } on TimeoutException {
      throw const ModuleDataException(
        'The cooperative API did not respond. Check your connection and retry.',
      );
    } on http.ClientException {
      throw const ModuleDataException(
        'The cooperative API is unreachable. Check your connection and retry.',
      );
    }

    if (response.statusCode == 401) {
      throw const ModuleDataException(
        'Your session has expired. Sign in again to continue.',
      );
    }
    if (response.statusCode == 403) {
      throw const ModuleDataException(
        'Your role is not authorized to read this module.',
      );
    }
    if (response.statusCode != 200) {
      throw ModuleDataException(
        'The cooperative API returned status ${response.statusCode}.',
      );
    }

    try {
      return jsonDecode(response.body);
    } on FormatException {
      throw const ModuleDataException(
        'The cooperative API returned an unreadable response.',
      );
    }
  }

  String _text(dynamic value, [String fallback = '']) {
    if (value == null) return fallback;
    final text = value.toString().trim();
    return text.isEmpty ? fallback : text;
  }

  String? _nullIfEmpty(String value) => value.isEmpty ? null : value;

  double? _number(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    if (value is Map && value['\$numberDecimal'] != null) {
      return double.tryParse(value['\$numberDecimal'].toString());
    }
    return double.tryParse(value.toString());
  }

  DateTime? _date(dynamic value) {
    if (value == null) return null;
    if (value is DateTime) return value;
    return DateTime.tryParse(value.toString());
  }
}

class _ModuleSession {
  const _ModuleSession({required this.token, required this.isStaging});

  final String token;
  final bool isStaging;
}
