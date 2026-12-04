import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/entities/user_entity.dart';

class StorageException implements Exception {
  final String message;

  const StorageException(this.message);

  @override
  String toString() => 'StorageException: $message';
}

abstract class AuthLocalDataSource {
  Future<void> clearAuthSession();

  Future<void> saveRole(UserRole role);

  Future<UserRole?> getRole();
  Future<void> saveAccessToken(String token);
  Future<String?> getAccessToken();
  Future<void> saveUser(UserRole role, String userId);
  Future<void> saveUserName(String name);
  Future<void> saveIsStagingSession(bool isStaging);
  Future<String?> getUserId();
  Future<bool?> getIsStagingSession();
  Future<void> savePermissionsSnapshot(String snapshot);
  Future<String?> getPermissionsSnapshot();
  Future<void> clearPermissionsSnapshot();
}

class AuthLocalDataSourceImpl implements AuthLocalDataSource {
  static const _authSessionKeys = <String>[
    'auth_access_token',
    'auth_refresh_token',
    'auth_user_id',
    'auth_user_role',
    'auth_user_name',
    'auth_is_staging',
  ];
  static const _permissionSnapshotKey = 'auth_permissions_snapshot';

  final SharedPreferences _preferences;

  const AuthLocalDataSourceImpl(this._preferences);

  @override
  Future<void> clearAuthSession() async {
    try {
      for (final key in _authSessionKeys) {
        final removed = await _preferences.remove(key);
        if (!removed) {
          throw StorageException('Could not clear the stored auth session.');
        }
      }
    } on StorageException {
      rethrow;
    } catch (error, stackTrace) {
      Error.throwWithStackTrace(
        StorageException('Could not clear the stored auth session: $error'),
        stackTrace,
      );
    }
    // The permission snapshot is optional session metadata; a missing key must
    // not make logout fail.
    await _preferences.remove(_permissionSnapshotKey);
  }

  @override
  Future<void> saveRole(UserRole role) async {
    try {
      final saved = await _preferences.setString('auth_user_role', role.name);
      if (!saved) {
        throw const StorageException('Could not save the selected user role.');
      }
    } on StorageException {
      rethrow;
    } catch (error, stackTrace) {
      Error.throwWithStackTrace(
        StorageException('Could not save the selected user role: $error'),
        stackTrace,
      );
    }
  }

  @override
  Future<UserRole?> getRole() async {
    try {
      final roleName = _preferences.getString('auth_user_role');
      for (final role in UserRole.values) {
        if (role.name == roleName) {
          return role;
        }
      }
      return null;
    } catch (error, stackTrace) {
      Error.throwWithStackTrace(
        StorageException('Could not read the stored user role: $error'),
        stackTrace,
      );
    }
  }

  @override
  Future<void> saveAccessToken(String token) async {
    if (!await _preferences.setString('auth_access_token', token)) {
      throw const StorageException('Could not save the API session.');
    }
  }

  @override
  Future<String?> getAccessToken() async {
    return _preferences.getString('auth_access_token');
  }

  @override
  Future<void> saveUser(UserRole role, String userId) async {
    await saveRole(role);
    if (!await _preferences.setString('auth_user_id', userId)) {
      throw const StorageException('Could not save the authenticated user.');
    }
  }

  @override
  Future<void> saveUserName(String name) async {
    await _preferences.setString('auth_user_name', name);
  }

  @override
  Future<void> saveIsStagingSession(bool isStaging) async {
    if (!await _preferences.setBool('auth_is_staging', isStaging)) {
      throw const StorageException('Could not save the session type.');
    }
  }

  @override
  Future<String?> getUserId() async {
    return _preferences.getString('auth_user_id');
  }

  @override
  Future<bool?> getIsStagingSession() async {
    return _preferences.getBool('auth_is_staging');
  }

  @override
  Future<void> savePermissionsSnapshot(String snapshot) async {
    if (!await _preferences.setString(_permissionSnapshotKey, snapshot)) {
      throw const StorageException(
        'Could not save the effective permission snapshot.',
      );
    }
  }

  @override
  Future<String?> getPermissionsSnapshot() async {
    return _preferences.getString(_permissionSnapshotKey);
  }

  @override
  Future<void> clearPermissionsSnapshot() async {
    await _preferences.remove(_permissionSnapshotKey);
  }
}
