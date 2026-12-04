import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mais_coop_app/core/navigation/module_definition.dart';
import 'package:mais_coop_app/core/network/permissions_service.dart';
import 'package:mais_coop_app/features/auth/data/data_sources/auth_local_data_source.dart';
import 'package:mais_coop_app/features/auth/domain/entities/user_entity.dart';

class _FakeStorage implements AuthLocalDataSource {
  _FakeStorage({
    this.token = 'jwt-token',
    this.role = UserRole.cashier,
    this.staging = false,
  });

  String? token;
  UserRole? role;
  String? userId = 'USER-1';
  bool staging;
  String? snapshot;
  int clearSnapshotCalls = 0;

  @override
  Future<void> clearAuthSession() async {
    token = null;
    role = null;
    userId = null;
    snapshot = null;
  }

  @override
  Future<void> clearPermissionsSnapshot() async {
    clearSnapshotCalls++;
    snapshot = null;
  }

  @override
  Future<String?> getAccessToken() async => token;

  @override
  Future<bool?> getIsStagingSession() async => staging;

  @override
  Future<String?> getPermissionsSnapshot() async => snapshot;

  @override
  Future<UserRole?> getRole() async => role;

  @override
  Future<String?> getUserId() async => userId;

  @override
  Future<void> saveAccessToken(String value) async => token = value;

  @override
  Future<void> saveIsStagingSession(bool value) async => staging = value;

  @override
  Future<void> savePermissionsSnapshot(String value) async =>
      snapshot = value;

  @override
  Future<void> saveRole(UserRole value) async => role = value;

  @override
  Future<void> saveUser(UserRole value, String id) async {
    role = value;
    userId = id;
  }

  @override
  Future<void> saveUserName(String name) async {}
}

String _body({String role = 'cashier', Map<String, dynamic>? modules}) {
  return jsonEncode({
    'role': role,
    'scope': {'type': 'single-branch'},
    'modules': modules ??
        {
          '03': {'view': true, 'create': true, 'edit': true},
        },
    'version': 1,
  });
}

void main() {
  test('loads and caches the normal-session permission snapshot', () async {
    final storage = _FakeStorage();
    var requests = 0;
    late Uri requested;
    final service = PermissionsService(
      storage: storage,
      client: MockClient((request) async {
        requests++;
        requested = request.url;
        return http.Response(_body(), 200);
      }),
    );

    final snapshot = await service.load();
    expect(snapshot.role, 'cashier');
    expect(snapshot.can('03', ModuleAction.create), isTrue);
    expect(requested.path, '/api/auth/permissions');
    expect(storage.snapshot, isNotNull);

    final cached = await service.load();
    expect(cached.role, 'cashier');
    expect(requests, 1);
  });

  test('uses the staging permissions endpoint for staging sessions', () async {
    final storage = _FakeStorage(
      token: 'staging-jwt',
      staging: true,
    );
    late Uri requested;
    final service = PermissionsService(
      storage: storage,
      client: MockClient((request) async {
        requested = request.url;
        return http.Response(_body(), 200);
      }),
    );

    await service.load();
    expect(requested.path, '/api/staging/permissions');
  });

  test('rejects a snapshot that does not match the signed-in role', () async {
    final storage = _FakeStorage(role: UserRole.cashier);
    final service = PermissionsService(
      storage: storage,
      client: MockClient((_) async => http.Response(
            _body(role: 'headAdmin'),
            200,
          )),
    );

    await expectLater(
      service.load(),
      throwsA(isA<PermissionsUnavailableException>().having(
        (error) => error.sessionExpired,
        'sessionExpired',
        isTrue,
      )),
    );
    expect(storage.snapshot, isNull);
    expect(storage.clearSnapshotCalls, greaterThan(0));
  });

  test('expired sessions clear the cached snapshot', () async {
    final storage = _FakeStorage();
    final service = PermissionsService(
      storage: storage,
      client: MockClient((_) async => http.Response('{}', 401)),
    );

    await expectLater(
      service.load(),
      throwsA(isA<PermissionsUnavailableException>().having(
        (error) => error.sessionExpired,
        'sessionExpired',
        isTrue,
      )),
    );
    expect(storage.snapshot, isNull);
  });

  test('unreadable payloads fail closed', () async {
    final storage = _FakeStorage();
    final service = PermissionsService(
      storage: storage,
      client: MockClient((_) async => http.Response('not json', 200)),
    );

    await expectLater(
      service.load(),
      throwsA(isA<PermissionsUnavailableException>()),
    );
  });

  test('offline staging token never calls the API', () async {
    final storage = _FakeStorage(token: 'staging-token', staging: true);
    var requests = 0;
    final service = PermissionsService(
      storage: storage,
      client: MockClient((_) async {
        requests++;
        return http.Response(_body(), 200);
      }),
    );

    await expectLater(
      service.load(),
      throwsA(isA<PermissionsUnavailableException>()),
    );
    expect(requests, 0);
  });

  test('resolveAccess degrades to view-only hints on network failure', () async {
    final storage = _FakeStorage();
    final service = PermissionsService(
      storage: storage,
      client: MockClient((_) async {
        throw http.ClientException('offline');
      }),
    );

    final resolution = await service.resolveAccess(UserRole.cashier);

    expect(resolution.isAuthoritative, isFalse);
    expect(resolution.degradedReason, isNotNull);
    expect(resolution.access.canView('03'), isTrue);
    expect(resolution.access.can('03', ModuleAction.create), isFalse);
  });

  test('cached snapshot cannot leak across a different user', () async {
    final storage = _FakeStorage();
    var requests = 0;
    final service = PermissionsService(
      storage: storage,
      client: MockClient((_) async {
        requests++;
        return http.Response(_body(), 200);
      }),
    );

    await service.load();
    storage.userId = 'USER-2';
    await service.load();

    expect(requests, 2);
  });
}
