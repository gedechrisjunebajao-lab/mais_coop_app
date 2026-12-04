import '../../../core/network/coop_api_client.dart';

class TreasuryRepository {
  TreasuryRepository({CoopApiClient? apiClient})
      : _api = apiClient ?? CoopApiClient();

  final CoopApiClient _api;

  Future<List<Map<String, dynamic>>> getVouchers({
    String? status,
    String? voucherType,
    String? memberId,
  }) async {
    final query = Uri(
      queryParameters: {
        if (status != null && status.isNotEmpty) 'status': status,
        if (voucherType != null && voucherType.isNotEmpty)
          'voucherType': voucherType,
        if (memberId != null && memberId.isNotEmpty) 'memberId': memberId,
      },
    ).query;
    final path = query.isEmpty
        ? '/api/cooperative/vouchers'
        : '/api/cooperative/vouchers?$query';
    final data = await _api.get(path);
    if (data is! List) return const [];
    return data
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<Map<String, dynamic>> createVoucher({
    required String memberId,
    required String transactionType,
    required String voucherType,
    required String amount,
    required String paymentMethod,
    required String referenceNumber,
    required String description,
    String? relatedLoanId,
    String? idempotencyKey,
  }) async {
    final data = await _api.post(
      '/api/cooperative/vouchers',
      idempotencyKey: idempotencyKey,
      body: {
        'memberId': memberId.trim(),
        'transactionType': transactionType,
        'voucherType': voucherType,
        'amount': amount.trim(),
        'paymentMethod': paymentMethod,
        'referenceNumber': referenceNumber.trim(),
        'description': description.trim(),
        if (relatedLoanId != null && relatedLoanId.trim().isNotEmpty)
          'relatedLoanId': relatedLoanId.trim(),
        if (idempotencyKey != null && idempotencyKey.trim().isNotEmpty)
          'idempotencyKey': idempotencyKey.trim(),
      },
    );
    return data is Map<String, dynamic>
        ? data
        : Map<String, dynamic>.from(data as Map);
  }

  Future<void> verifyVoucher(String transactionId) async {
    await _api.patch('/api/cooperative/vouchers/$transactionId/verify');
  }

  Future<void> postVoucher(String transactionId) async {
    await _api.patch('/api/cooperative/vouchers/$transactionId/post');
  }

  Future<List<Map<String, dynamic>>> getChecks({
    String? clearingStatus,
  }) async {
    final query = Uri(
      queryParameters: {
        if (clearingStatus != null && clearingStatus.isNotEmpty)
          'clearingStatus': clearingStatus,
      },
    ).query;
    final path = query.isEmpty
        ? '/api/cooperative/checks'
        : '/api/cooperative/checks?$query';
    final data = await _api.get(path);
    if (data is! List) return const [];
    return data
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  Future<Map<String, dynamic>> createCheck({
    required String checkNumber,
    required String drawerBank,
    required String amount,
    required String memberId,
    String description = '',
  }) async {
    final data = await _api.post(
      '/api/cooperative/checks',
      body: {
        'checkNumber': checkNumber.trim(),
        'drawerBank': drawerBank.trim(),
        'amount': amount.trim(),
        'memberId': memberId.trim(),
        if (description.trim().isNotEmpty) 'description': description.trim(),
      },
    );
    return data is Map<String, dynamic>
        ? data
        : Map<String, dynamic>.from(data as Map);
  }

  Future<void> updateCheckStatus({
    required String transactionId,
    required String clearingStatus,
  }) async {
    await _api.patch(
      '/api/cooperative/checks/$transactionId/status',
      body: {'clearingStatus': clearingStatus},
    );
  }
}
