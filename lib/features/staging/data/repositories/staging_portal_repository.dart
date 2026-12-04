import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:mais_coop_app/core/network/api_config.dart';
import 'package:mais_coop_app/features/auth/domain/entities/user_entity.dart';

class StagingAccountEntity {
  final String id;
  final String memberId;
  final String name;
  final String email;
  final String role;
  final String membershipStatus;
  final String accountStatus;
  final double shareCapital;
  final double savingsBalance;
  final String? lastLoginAt;

  const StagingAccountEntity({
    required this.id,
    required this.memberId,
    required this.name,
    required this.email,
    required this.role,
    required this.membershipStatus,
    required this.accountStatus,
    required this.shareCapital,
    required this.savingsBalance,
    this.lastLoginAt,
  });

  factory StagingAccountEntity.fromJson(Map<String, dynamic> json) {
    return StagingAccountEntity(
      id: json['id']?.toString() ?? '',
      memberId: json['memberId']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      role: json['role']?.toString() ?? 'member',
      membershipStatus: json['membershipStatus']?.toString() ?? 'Active',
      accountStatus: json['accountStatus']?.toString() ?? 'Active',
      shareCapital: (json['shareCapital'] as num?)?.toDouble() ?? 0,
      savingsBalance: (json['savingsBalance'] as num?)?.toDouble() ?? 0,
      lastLoginAt: json['lastLoginAt']?.toString(),
    );
  }
}

class StagingAccountsResult {
  final List<StagingAccountEntity> records;
  final int page;
  final int limit;
  final int total;
  final int pages;

  const StagingAccountsResult({
    required this.records,
    required this.page,
    required this.limit,
    required this.total,
    required this.pages,
  });
}

class StagingPortalRepository {
  final SharedPreferences _preferences;

  const StagingPortalRepository(this._preferences);

  static const List<StagingAccountEntity> fallbackStagingAccounts = [
    StagingAccountEntity(
      id: 'MEM-001',
      memberId: 'MC-2026-001',
      name: 'Member1 MAIS',
      email: 'member1@maiscoop.test',
      role: 'member',
      membershipStatus: 'Active',
      accountStatus: 'Active',
      shareCapital: 15000,
      savingsBalance: 10000,
    ),
    StagingAccountEntity(
      id: 'EMP-LO-001',
      memberId: '',
      name: 'Jordan Lee',
      email: 'loan.officer@maiscoop.test',
      role: 'loanOfficer',
      membershipStatus: 'Active',
      accountStatus: 'Active',
      shareCapital: 0,
      savingsBalance: 0,
    ),
    StagingAccountEntity(
      id: 'EMP-AO-001',
      memberId: '',
      name: 'Maria Santos',
      email: 'accounting.officer@maiscoop.test',
      role: 'accountingOfficer',
      membershipStatus: 'Active',
      accountStatus: 'Active',
      shareCapital: 0,
      savingsBalance: 0,
    ),
    StagingAccountEntity(
      id: 'EMP-BO-001',
      memberId: '',
      name: 'Carlos Reyes',
      email: 'bookkeeping.officer@maiscoop.test',
      role: 'bookkeepingOfficer',
      membershipStatus: 'Active',
      accountStatus: 'Active',
      shareCapital: 0,
      savingsBalance: 0,
    ),
    StagingAccountEntity(
      id: 'EMP-CS-001',
      memberId: '',
      name: 'Ana Cruz',
      email: 'cashier@maiscoop.test',
      role: 'cashier',
      membershipStatus: 'Active',
      accountStatus: 'Active',
      shareCapital: 0,
      savingsBalance: 0,
    ),
    StagingAccountEntity(
      id: 'EMP-AD-001',
      memberId: '',
      name: 'Admin User',
      email: 'admin@maiscoop.test',
      role: 'headAdmin',
      membershipStatus: 'Active',
      accountStatus: 'Active',
      shareCapital: 0,
      savingsBalance: 0,
    ),
  ];

  Future<StagingAccountsResult> getStagingAccounts({
    String search = '',
    String role = '',
    int page = 1,
    int limit = 20,
  }) async {
    final token = _preferences.getString('auth_access_token');
    
    List<StagingAccountEntity> getFilteredFallback() {
      var filtered = fallbackStagingAccounts;
      if (search.isNotEmpty) {
        final query = search.toLowerCase();
        filtered = filtered.where((a) =>
          a.name.toLowerCase().contains(query) ||
          a.email.toLowerCase().contains(query) ||
          a.id.toLowerCase().contains(query) ||
          a.memberId.toLowerCase().contains(query)
        ).toList();
      }
      if (role.isNotEmpty && role != 'all') {
        filtered = filtered.where((a) => a.role == role).toList();
      }
      return filtered;
    }

    if (token == 'staging-token') {
      final records = getFilteredFallback();
      return StagingAccountsResult(
        records: records,
        page: 1,
        limit: limit,
        total: records.length,
        pages: 1,
      );
    }

    try {
      final uri = Uri.parse('${ApiConfig.baseUrl}/api/staging/accounts').replace(
        queryParameters: {
          if (search.isNotEmpty) 'search': search,
          if (role.isNotEmpty && role != 'all') 'role': role,
          'page': page.toString(),
          'limit': limit.toString(),
        },
      );

      final response = await http.get(
        uri,
        headers: {
          'Content-Type': 'application/json',
          if (token != null) 'Authorization': 'Bearer $token',
        },
      ).timeout(const Duration(seconds: 5));

      if (response.statusCode != 200) {
        final records = getFilteredFallback();
        return StagingAccountsResult(
          records: records,
          page: 1,
          limit: limit,
          total: records.length,
          pages: 1,
        );
      }

      final data = jsonDecode(response.body) as Map<String, dynamic>;
      final recordsList = (data['records'] as List<dynamic>? ?? const [])
          .map((item) => StagingAccountEntity.fromJson(item as Map<String, dynamic>))
          .toList();

      final pagination = data['pagination'] as Map<String, dynamic>? ?? {};
      return StagingAccountsResult(
        records: recordsList.isNotEmpty ? recordsList : getFilteredFallback(),
        page: (pagination['page'] as num?)?.toInt() ?? page,
        limit: (pagination['limit'] as num?)?.toInt() ?? limit,
        total: (pagination['total'] as num?)?.toInt() ?? recordsList.length,
        pages: (pagination['pages'] as num?)?.toInt() ?? 1,
      );
    } catch (_) {
      final records = getFilteredFallback();
      return StagingAccountsResult(
        records: records,
        page: 1,
        limit: limit,
        total: records.length,
        pages: 1,
      );
    }
  }

  Future<String?> accessStagingRole(String identifier) async {
    try {
      final response = await http.post(
        Uri.parse('${ApiConfig.baseUrl}/api/staging/access'),
        headers: const {'Content-Type': 'application/json'},
        body: jsonEncode({'identifier': identifier}),
      ).timeout(const Duration(seconds: 5));

      if (response.statusCode == 200) {
        final body = jsonDecode(response.body) as Map<String, dynamic>;
        final respToken = body['accessToken'] as String?;
        final user = body['user'] as Map<String, dynamic>?;

        if (respToken != null && user != null) {
          final roleStr = user['role'] as String?;
          final roleValue = switch (roleStr) {
            'member' => UserRole.member,
            'loanOfficer' => UserRole.loanOfficer,
            'accountingOfficer' => UserRole.accountingOfficer,
            'bookkeepingOfficer' => UserRole.bookkeepingOfficer,
            'cashier' => UserRole.cashier,
            'headAdmin' => UserRole.headAdmin,
            'itAdmin' => UserRole.itAdmin,
            _ => null,
          };

          if (roleValue != null) {
            await _preferences.setBool('auth_is_staging', true);
            await _preferences.setString('auth_access_token', respToken);
            await _preferences.setString('auth_user_role', roleValue.name);
            await _preferences.setString('auth_user_id', user['id'] as String);
            await _preferences.setString('auth_user_name', user['name'] as String);

            return switch (roleValue) {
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
        }
      }
    } catch (_) {}

    final role = switch (identifier) {
      'member1@maiscoop.test' => UserRole.member,
      'loan.officer@maiscoop.test' => UserRole.loanOfficer,
      'accounting.officer@maiscoop.test' => UserRole.accountingOfficer,
      'bookkeeping.officer@maiscoop.test' => UserRole.bookkeepingOfficer,
      'cashier@maiscoop.test' => UserRole.cashier,
      'admin@maiscoop.test' => UserRole.headAdmin,
      'it.admin@maiscoop.test' => UserRole.itAdmin,
      _ => UserRole.member,
    };

    await _preferences.setBool('auth_is_staging', true);
    await _preferences.setString('auth_access_token', 'staging-token');
    await _preferences.setString('auth_user_role', role.name);
    await _preferences.setString('auth_user_id', 'STG-ID-${role.name}');
    await _preferences.setString('auth_user_name', identifier.split('@')[0]);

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
}
