import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

import '../../features/auth/data/data_sources/auth_local_data_source.dart';
import '../../features/auth/domain/entities/user_entity.dart';
import '../authorization/access_control.dart';
import '../authorization/permission_snapshot.dart';
import 'api_config.dart';
import 'auth_session.dart';

/// Result of resolving module access for a signed-in role.
///
/// A degraded resolution carries the local view-only hint plus a reason, so the
/// user sees an explicit state instead of an unexplained empty catalogue.
class PermissionResolution {
  const PermissionResolution({
    required this.access,
    this.snapshot,
    this.degradedReason,
    this.sessionExpired = false,
  });

  final AccessControl access;
  final PermissionSnapshot? snapshot;
  final String? degradedReason;
  final bool sessionExpired;

  bool get isAuthoritative => access.isAuthoritative;
}

/// Raised when effective permissions cannot be established. The router gate
/// renders an explicit state and protected writes stay denied.
class PermissionsUnavailableException implements Exception {
  const PermissionsUnavailableException(
    this.message, {
    this.sessionExpired = false,
  });

  final String message;
  final bool sessionExpired;

  @override
  String toString() => message;
}

/// Fetches, validates, caches, and clears the backend permission snapshot.
///
/// The snapshot is bound to the stored authenticated identity and is discarded
/// on logout, role change, or an expired session response.
class PermissionsService {
  PermissionsService({
    AuthLocalDataSource? storage,
    http.Client? client,
  })  : _storageSource = storage,
        _client = client ?? http.Client();

  final AuthLocalDataSource? _storageSource;
  final http.Client _client;

  PermissionSnapshot? _cached;
  String? _cachedUserId;
  UserRole? _cachedRole;

  PermissionSnapshot? get cachedSnapshot => _cached;

  /// Resolves access for a role. When the snapshot cannot be loaded, the
  /// caller receives a view-only hint plus the reason, never write grants.
  Future<PermissionResolution> resolveAccess(UserRole role) async {
    try {
      final snapshot = await load();
      return PermissionResolution(
        access: AccessControl.fromSnapshot(role, snapshot),
        snapshot: snapshot,
      );
    } on PermissionsUnavailableException catch (error) {
      return PermissionResolution(
        access: AccessControl.forRole(role),
        degradedReason: error.message,
        sessionExpired: error.sessionExpired,
      );
    }
  }

  Future<PermissionSnapshot> load({bool forceRefresh = false}) async {
    final storage = _storageSource;
    if (storage == null) {
      throw const PermissionsUnavailableException(
        'Permission storage is not configured for this session.',
      );
    }

    final token = await storage.getAccessToken();
    final role = await storage.getRole();
    final userId = await storage.getUserId();
    if (token == null || token.isEmpty || role == null || userId == null) {
      await clear();
      throw const PermissionsUnavailableException(
        'Your session has ended. Sign in again to continue.',
        sessionExpired: true,
      );
    }

    if (!forceRefresh) {
      if (_cached != null &&
          _cachedRole == role &&
          _cachedUserId == userId) {
        return _cached!;
      }
      final cached = await _readCached(storage, role, userId);
      if (cached != null) return cached;
    }

    if (token == 'staging-token') {
      throw const PermissionsUnavailableException(
        'Effective permissions are unavailable for an offline staging '
        'session. Connect to the staging API and sign in again.',
      );
    }

    final staging = isStagingSession(
      token,
      await storage.getIsStagingSession(),
    );
    final path = staging ? '/api/staging/permissions' : '/api/auth/permissions';

    late final http.Response response;
    try {
      response = await _client
          .get(
            Uri.parse('${ApiConfig.baseUrl}$path'),
            headers: {'Authorization': 'Bearer $token'},
          )
          .timeout(const Duration(seconds: 10));
    } on TimeoutException {
      throw const PermissionsUnavailableException(
        'The permission service did not respond. Check your connection and retry.',
      );
    } on http.ClientException {
      throw const PermissionsUnavailableException(
        'The permission service is unreachable. Check your connection and retry.',
      );
    }

    if (response.statusCode == 401) {
      await clear();
      throw const PermissionsUnavailableException(
        'Your session has expired. Sign in again to continue.',
        sessionExpired: true,
      );
    }
    if (response.statusCode != 200) {
      throw PermissionsUnavailableException(
        'The permission service returned status ${response.statusCode}.',
      );
    }

    late final Map<String, dynamic> body;
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Permission response is not an object.');
      }
      body = decoded;
    } on FormatException {
      throw const PermissionsUnavailableException(
        'The permission service returned an unreadable response.',
      );
    }

    final snapshot = PermissionSnapshot.fromJson(body);
    if (!snapshot.matchesRole(role)) {
      await clear();
      throw const PermissionsUnavailableException(
        'The permission response does not match the signed-in role.',
        sessionExpired: true,
      );
    }
    if (snapshot.version < 1) {
      throw const PermissionsUnavailableException(
        'The permission response version is not supported.',
      );
    }

    await _writeCached(storage, snapshot, userId);
    _cached = snapshot;
    _cachedUserId = userId;
    _cachedRole = role;
    return snapshot;
  }

  Future<PermissionSnapshot?> _readCached(
    AuthLocalDataSource storage,
    UserRole role,
    String userId,
  ) async {
    final raw = await storage.getPermissionsSnapshot();
    if (raw == null || raw.isEmpty) return null;
    try {
      final envelope = jsonDecode(raw);
      if (envelope is! Map<String, dynamic>) return null;
      if (envelope['userId'] != userId || envelope['role'] != role.name) {
        return null;
      }
      final payload = envelope['snapshot'];
      if (payload is! Map<String, dynamic>) return null;
      final snapshot = PermissionSnapshot.fromJson(payload);
      if (!snapshot.matchesRole(role)) return null;
      _cached = snapshot;
      _cachedUserId = userId;
      _cachedRole = role;
      return snapshot;
    } on FormatException {
      return null;
    } on PermissionFormatException {
      return null;
    }
  }

  Future<void> _writeCached(
    AuthLocalDataSource storage,
    PermissionSnapshot snapshot,
    String userId,
  ) async {
    await storage.savePermissionsSnapshot(jsonEncode({
      'userId': userId,
      'role': snapshot.role,
      'snapshot': snapshot.toJson(),
    }));
  }

  Future<void> clear() async {
    _cached = null;
    _cachedUserId = null;
    _cachedRole = null;
    await _storageSource?.clearPermissionsSnapshot();
  }
}
