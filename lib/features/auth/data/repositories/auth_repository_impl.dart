import 'dart:async';
import 'dart:developer' as developer;
import 'dart:convert';

import 'package:http/http.dart' as http;

import 'package:mais_coop_app/features/auth/domain/entities/user_entity.dart';
import 'package:mais_coop_app/features/auth/domain/repositories/auth_repository.dart';
import 'package:mais_coop_app/features/auth/data/data_sources/auth_local_data_source.dart';
import 'package:mais_coop_app/core/network/api_config.dart';

class AuthRepositoryImpl implements AuthRepository {
  final AuthLocalDataSource _localDataSource;

  const AuthRepositoryImpl(this._localDataSource);

  @override
  Future<bool> logout() async {
    try {
      await _localDataSource.clearAuthSession();
      return true;
    } on StorageException catch (error, stackTrace) {
      developer.log(
        'Unable to clear the local authentication session.',
        name: 'AuthRepository',
        error: error,
        stackTrace: stackTrace,
      );
      return false;
    }
  }

  @override
  Future<String?> login(String email, String password) async {
    late final http.Response response;
    try {
      response = await http
          .post(
            Uri.parse('${ApiConfig.baseUrl}/api/auth/login'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({'email': email, 'password': password}),
          )
          .timeout(const Duration(seconds: 10));
    } on TimeoutException {
      throw Exception(
        'The MAIS COOP API did not respond at ${ApiConfig.baseUrl}. '
        'Make sure the backend is running and reachable.',
      );
    } on http.ClientException catch (error) {
      throw Exception(
        'Cannot connect to the MAIS COOP API at ${ApiConfig.baseUrl}. '
        'Start the backend and check the device network settings. $error',
      );
    }
    if (response.statusCode == 401 || response.statusCode == 400) {
      return null;
    }
    if (response.statusCode != 200) {
      throw Exception(
        'The MAIS COOP API returned ${response.statusCode}. Please try again later.',
      );
    }
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    return _saveSession(body);
  }

  @override
  Future<String?> register(
    String fullName,
    String email,
    String password,
  ) async {
    late final http.Response response;
    try {
      response = await http
          .post(
            Uri.parse('${ApiConfig.baseUrl}/api/auth/register'),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'fullName': fullName,
              'email': email,
              'password': password,
            }),
          )
          .timeout(const Duration(seconds: 10));
    } on TimeoutException {
      throw Exception(
        'The MAIS COOP API did not respond at ${ApiConfig.baseUrl}. '
        'Make sure the backend is running and reachable.',
      );
    } on http.ClientException catch (error) {
      throw Exception(
        'Cannot connect to the MAIS COOP API at ${ApiConfig.baseUrl}. '
        'Start the backend and check the device network settings. $error',
      );
    }

    if (response.statusCode != 201) {
      final message = _responseError(response);
      throw Exception(message);
    }
    final body = jsonDecode(response.body) as Map<String, dynamic>;
    return _saveSession(body);
  }

  String _responseError(http.Response response) {
    try {
      final body = jsonDecode(response.body);
      if (body is Map<String, dynamic> && body['message'] is String) {
        return body['message'] as String;
      }
    } on FormatException {
      // Use the status-based message for non-JSON API responses.
    }
    return 'The MAIS COOP API returned ${response.statusCode}. Please try again later.';
  }

  Future<String?> _saveSession(Map<String, dynamic> body) async {
    final token = body['accessToken'] as String;
    final user = body['user'] as Map<String, dynamic>;
    final role = switch (user['role']) {
      'member' => UserRole.member,
      'loanOfficer' => UserRole.loanOfficer,
      'accountingOfficer' => UserRole.accountingOfficer,
      'bookkeepingOfficer' => UserRole.bookkeepingOfficer,
      'cashier' => UserRole.cashier,
      'headAdmin' => UserRole.headAdmin,
      'itAdmin' => UserRole.itAdmin,
      _ => null,
    };
    if (role == null) return null;
    await _localDataSource.saveIsStagingSession(false);
    await _localDataSource.saveAccessToken(token);
    await _localDataSource.saveUser(role, user['id'] as String);
    await _localDataSource.saveUserName(user['name'] as String);
    return switch (role) {
      UserRole.member => '/member-dashboard',
      UserRole.employee => '/employee-dashboard',
      UserRole.loanOfficer => '/loan-officer-dashboard',
      UserRole.accountingOfficer => '/accounting-dashboard',
      UserRole.bookkeepingOfficer => '/bookkeeping-dashboard',
      UserRole.cashier => '/cashier-dashboard',
      UserRole.headAdmin => '/admin-dashboard',
      UserRole.itAdmin => '/it-admin-dashboard',
    };
  }

  @override
  Future<UserRole?> getCurrentRole() => _localDataSource.getRole();
}
