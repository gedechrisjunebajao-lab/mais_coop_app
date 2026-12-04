import '../../../core/network/coop_api_client.dart';

class GltxRepository {
  GltxRepository({CoopApiClient? apiClient})
      : _api = apiClient ?? CoopApiClient();

  final CoopApiClient _api;

  Future<List<Map<String, dynamic>>> getAccounts({
    String? type,
    bool? active,
  }) async {
    final query = Uri(
      queryParameters: {
        if (type != null && type.isNotEmpty) 'type': type,
        if (active != null) 'active': active.toString(),
      },
    ).query;
    final path = query.isEmpty
        ? '/api/cooperative/accounting/accounts'
        : '/api/cooperative/accounting/accounts?$query';
    final data = await _api.get(path);
    if (data is! List) return const [];
    return data
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<Map<String, dynamic>> createAccount({
    required String accountCode,
    required String accountName,
    required String accountType,
    required String normalBalance,
    String description = '',
  }) async {
    final data = await _api.post(
      '/api/cooperative/accounting/accounts',
      body: {
        'accountCode': accountCode.trim().toUpperCase(),
        'accountName': accountName.trim(),
        'accountType': accountType,
        'normalBalance': normalBalance,
        'description': description.trim(),
      },
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>> updateAccount(
    String idOrCode, {
    String? accountName,
    String? description,
    bool? isActive,
  }) async {
    final data = await _api.patch(
      '/api/cooperative/accounting/accounts/$idOrCode',
      body: {
        'accountName': ?accountName?.trim(),
        'description': ?description?.trim(),
        'isActive': ?isActive,
      },
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<void> deleteAccount(String idOrCode) async {
    await _api.delete('/api/cooperative/accounting/accounts/$idOrCode');
  }

  Future<List<Map<String, dynamic>>> getPeriods() async {
    final data = await _api.get('/api/cooperative/accounting/periods');
    if (data is! List) return const [];
    return data
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<Map<String, dynamic>> setPeriodStatus({
    required String period,
    required String status,
    String remarks = '',
  }) async {
    final data = await _api.put(
      '/api/cooperative/accounting/periods/${period.trim()}',
      body: {
        'status': status,
        if (remarks.trim().isNotEmpty) 'remarks': remarks.trim(),
      },
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<List<Map<String, dynamic>>> getJournals({
    String? status,
    String? period,
    int page = 1,
    int limit = 50,
  }) async {
    final query = Uri(
      queryParameters: {
        if (status != null && status.isNotEmpty) 'status': status,
        if (period != null && period.isNotEmpty) 'period': period,
        'page': '$page',
        'limit': '$limit',
      },
    ).query;
    final data = await _api.get('/api/cooperative/accounting/journals?$query');
    if (data is! List) return const [];
    return data
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
  }

  Future<Map<String, dynamic>> getJournal(String idOrNumber) async {
    final data = await _api.get('/api/cooperative/accounting/journals/$idOrNumber');
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>> createJournal({
    required String description,
    required String accountingPeriod,
    required String journalDate,
    required List<Map<String, dynamic>> lines,
    String? idempotencyKey,
  }) async {
    final data = await _api.post(
      '/api/cooperative/accounting/journals',
      idempotencyKey: idempotencyKey,
      body: {
        'description': description.trim(),
        'accountingPeriod': accountingPeriod.trim(),
        'journalDate': journalDate,
        'lines': lines,
      },
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>> updateDraftJournal(
    String idOrNumber, {
    required String description,
    required String accountingPeriod,
    required String journalDate,
    required List<Map<String, dynamic>> lines,
  }) async {
    final data = await _api.patch(
      '/api/cooperative/accounting/journals/$idOrNumber',
      body: {
        'description': description.trim(),
        'accountingPeriod': accountingPeriod.trim(),
        'journalDate': journalDate,
        'lines': lines,
      },
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<void> submitForVerification(String idOrNumber, {String remarks = ''}) async {
    await _api.patch(
      '/api/cooperative/accounting/journals/$idOrNumber/submit-verification',
      body: {'remarks': remarks.trim()},
    );
  }

  Future<void> verifyJournal(String idOrNumber, {String remarks = ''}) async {
    await _api.patch(
      '/api/cooperative/accounting/journals/$idOrNumber/verify',
      body: {'remarks': remarks.trim()},
    );
  }

  Future<void> submitForApproval(String idOrNumber, {String remarks = ''}) async {
    await _api.patch(
      '/api/cooperative/accounting/journals/$idOrNumber/submit-approval',
      body: {'remarks': remarks.trim()},
    );
  }

  Future<void> returnJournal(String idOrNumber, {required String remarks}) async {
    await _api.patch(
      '/api/cooperative/accounting/journals/$idOrNumber/return',
      body: {'remarks': remarks.trim()},
    );
  }

  Future<void> approveJournal(String idOrNumber, {String remarks = ''}) async {
    await _api.patch(
      '/api/cooperative/accounting/journals/$idOrNumber/approve',
      body: {'remarks': remarks.trim()},
    );
  }

  Future<Map<String, dynamic>> postJournal(
    String idOrNumber, {
    String remarks = '',
    String? idempotencyKey,
  }) async {
    final data = await _api.patch(
      '/api/cooperative/accounting/journals/$idOrNumber/post',
      idempotencyKey: idempotencyKey,
      body: {'remarks': remarks.trim()},
    );
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>> getLedger({
    String? accountCode,
    String? period,
    String? startDate,
    String? endDate,
    int page = 1,
    int limit = 50,
  }) async {
    final query = Uri(
      queryParameters: {
        if (accountCode != null && accountCode.isNotEmpty)
          'accountCode': accountCode,
        if (period != null && period.isNotEmpty) 'period': period,
        if (startDate != null && startDate.isNotEmpty) 'startDate': startDate,
        if (endDate != null && endDate.isNotEmpty) 'endDate': endDate,
        'page': '$page',
        'limit': '$limit',
      },
    ).query;
    final data = await _api.get('/api/cooperative/accounting/ledger?$query');
    return Map<String, dynamic>.from(data as Map);
  }

  Future<Map<String, dynamic>> getTrialBalance({String? period}) async {
    final query = Uri(
      queryParameters: {
        if (period != null && period.isNotEmpty) 'period': period,
      },
    ).query;
    final path = query.isEmpty
        ? '/api/cooperative/accounting/trial-balance'
        : '/api/cooperative/accounting/trial-balance?$query';
    final data = await _api.get(path);
    return Map<String, dynamic>.from(data as Map);
  }
}
