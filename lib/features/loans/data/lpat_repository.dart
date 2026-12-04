import '../../../core/network/coop_api_client.dart';

class LpatRepository {
  LpatRepository({CoopApiClient? apiClient})
      : _api = apiClient ?? CoopApiClient();

  final CoopApiClient _api;

  Future<Map<String, dynamic>> getPortfolio({
    String? status,
    String? productId,
    String? startDate,
    String? endDate,
    String? search,
    int page = 1,
    int limit = 25,
  }) async {
    final session = await _api.readSession();
    final basePath = session.isStaging
        ? '/api/staging/lpat/portfolio'
        : '/api/cooperative/lpat/portfolio';

    final query = Uri(
      queryParameters: {
        if (status != null && status.isNotEmpty) 'status': status,
        if (productId != null && productId.isNotEmpty) 'productId': productId,
        if (startDate != null && startDate.isNotEmpty) 'startDate': startDate,
        if (endDate != null && endDate.isNotEmpty) 'endDate': endDate,
        if (search != null && search.trim().isNotEmpty) 'search': search.trim(),
        'page': '$page',
        'limit': '$limit',
      },
    ).query;

    final data = await _api.get('$basePath?$query');
    if (data is! Map) {
      throw const FormatException('Invalid LPAT portfolio response.');
    }
    return Map<String, dynamic>.from(data);
  }
}
