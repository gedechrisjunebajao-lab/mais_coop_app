import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

import 'api_config.dart';
import 'api_exception.dart';
import 'auth_session.dart';

class CoopSessionContext {
  const CoopSessionContext({
    required this.token,
    required this.isStaging,
    required this.userId,
  });

  final String token;
  final bool isStaging;
  final String? userId;
}

/// Shared authenticated HTTP client for normal and staging cooperative APIs.
///
/// Enforces normal/staging session isolation and maps backend JSON errors into
/// [ApiException] without fabricating fallback data.
class CoopApiClient {
  CoopApiClient({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Future<CoopSessionContext> readSession() async {
    final prefs = await SharedPreferences.getInstance();
    final token = prefs.getString('auth_access_token');
    if (token == null || token.isEmpty) {
      throw const ApiException(401, 'Authentication required. Please sign in.');
    }
    final staging = isStagingSession(token, prefs.getBool('auth_is_staging'));
    return CoopSessionContext(
      token: token,
      isStaging: staging,
      userId: prefs.getString('auth_user_id'),
    );
  }

  Future<dynamic> get(String path) => _send('GET', path);

  Future<dynamic> post(
    String path, {
    Object? body,
    String? idempotencyKey,
  }) =>
      _send('POST', path, body: body, idempotencyKey: idempotencyKey);

  Future<dynamic> patch(
    String path, {
    Object? body,
    String? idempotencyKey,
  }) =>
      _send('PATCH', path, body: body, idempotencyKey: idempotencyKey);

  Future<dynamic> put(
    String path, {
    Object? body,
    String? idempotencyKey,
  }) =>
      _send('PUT', path, body: body, idempotencyKey: idempotencyKey);

  Future<dynamic> delete(String path) => _send('DELETE', path);

  Future<dynamic> _send(
    String method,
    String path, {
    Object? body,
    String? idempotencyKey,
  }) async {
    final session = await readSession();
    if (session.isStaging && path.startsWith('/api/cooperative/')) {
      throw const ApiException(
        403,
        'This feature is not available in staging mode. Sign in to the cooperative environment to continue.',
      );
    }

    final uri = Uri.parse('${ApiConfig.baseUrl}$path');
    final headers = <String, String>{
      'Authorization': 'Bearer ${session.token}',
      if (body != null) 'Content-Type': 'application/json',
      if (idempotencyKey != null && idempotencyKey.trim().isNotEmpty)
        'Idempotency-Key': idempotencyKey.trim(),
    };
    final encodedBody = body == null ? null : jsonEncode(body);

    late final http.Response response;
    try {
      switch (method) {
        case 'GET':
          response = await _client
              .get(uri, headers: headers)
              .timeout(const Duration(seconds: 15));
        case 'POST':
          response = await _client
              .post(uri, headers: headers, body: encodedBody)
              .timeout(const Duration(seconds: 15));
        case 'PATCH':
          response = await _client
              .patch(uri, headers: headers, body: encodedBody)
              .timeout(const Duration(seconds: 15));
        case 'PUT':
          response = await _client
              .put(uri, headers: headers, body: encodedBody)
              .timeout(const Duration(seconds: 15));
        case 'DELETE':
          response = await _client
              .delete(uri, headers: headers)
              .timeout(const Duration(seconds: 15));
        default:
          throw ApiException(400, 'Unsupported HTTP method: $method');
      }
    } on TimeoutException {
      throw const ApiException(
        504,
        'Request timed out. Check your connection and try again.',
      );
    } on http.ClientException catch (error) {
      throw ApiException(503, 'Network error: ${error.message}');
    }

    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiException(
        response.statusCode,
        _extractErrorMessage(response.body, response.statusCode),
      );
    }

    if (response.body.trim().isEmpty) return null;
    try {
      return jsonDecode(response.body);
    } on FormatException {
      throw ApiException(
        response.statusCode,
        'Server returned an unreadable response.',
      );
    }
  }

  String _extractErrorMessage(String rawBody, int statusCode) {
    try {
      final decoded = jsonDecode(rawBody);
      if (decoded is Map<String, dynamic>) {
        final msg = decoded['message']?.toString();
        if (msg != null && msg.trim().isNotEmpty) return msg;
        final nested = decoded['error'];
        if (nested is Map && nested['message'] != null) {
          return nested['message'].toString();
        }
      }
    } catch (_) {
      // Ignore non-JSON error bodies.
    }
    if (statusCode == 401) return 'Session expired or invalid. Sign in again.';
    if (statusCode == 403) return 'You do not have permission for this action.';
    return 'Request failed with status $statusCode.';
  }
}
