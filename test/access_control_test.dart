import 'package:flutter_test/flutter_test.dart';
import 'package:mais_coop_app/core/authorization/access_control.dart';
import 'package:mais_coop_app/core/authorization/permission_snapshot.dart';
import 'package:mais_coop_app/core/navigation/module_definition.dart';
import 'package:mais_coop_app/features/auth/domain/entities/user_entity.dart';

Map<String, dynamic> validPayload({String role = 'cashier'}) {
  return {
    'role': role,
    'scope': {'type': 'single-branch'},
    'modules': {
      '03': {
        'view': true,
        'create': true,
        'edit': true,
        'verify': false,
        'approve': false,
        'post': false,
      },
      '05': {'view': false, 'approve': false},
    },
    'version': 1,
  };
}

void main() {
  group('permission snapshot contract', () {
    test('parses only granted actions and ignores empty modules', () {
      final snapshot = PermissionSnapshot.fromJson(validPayload());

      expect(snapshot.role, 'cashier');
      expect(snapshot.scopeType, 'single-branch');
      expect(snapshot.version, 1);
      expect(snapshot.userRole, UserRole.cashier);
      expect(snapshot.modules.keys, ['03']);
      expect(snapshot.actionsFor('03'), {
        ModuleAction.view,
        ModuleAction.create,
        ModuleAction.edit,
      });
      expect(snapshot.canView('05'), isFalse);
      expect(snapshot.can('03', ModuleAction.post), isFalse);
    });

    test('rejects malformed payloads instead of granting access', () {
      final malformed = <Map<String, dynamic>>[
        {...validPayload()}..remove('role'),
        {...validPayload(), 'role': ''},
        {...validPayload()}..remove('version'),
        {...validPayload(), 'version': '1'},
        {...validPayload()}..remove('scope'),
        {...validPayload(), 'scope': {'type': ''}},
        {...validPayload()}..remove('modules'),
        {...validPayload(), 'modules': []},
        {
          ...validPayload(),
          'modules': {
            '03': {'view': 'yes'},
          },
        },
      ];

      for (final payload in malformed) {
        expect(
          () => PermissionSnapshot.fromJson(payload),
          throwsA(isA<PermissionFormatException>()),
          reason: 'payload $payload should be rejected',
        );
      }
    });

    test('round trips through JSON without granting extra actions', () {
      final snapshot = PermissionSnapshot.fromJson(validPayload());
      final restored = PermissionSnapshot.fromJson(snapshot.toJson());

      expect(restored.role, snapshot.role);
      expect(restored.actionsFor('03'), snapshot.actionsFor('03'));
      expect(restored.can('03', ModuleAction.release), isFalse);
    });
  });

  group('access control snapshot gating', () {
    test('static role hints are view-only navigation fallbacks', () {
      final access = AccessControl.forRole(UserRole.cashier);

      expect(access.isAuthoritative, isFalse);
      expect(access.canView('03'), isTrue);
      expect(access.can('03', ModuleAction.create), isFalse);
      expect(access.can('03', ModuleAction.edit), isFalse);
      expect(access.actionLabelsFor('03'), ['View']);
      expect(access.canView('05'), isFalse);
    });

    test('authoritative snapshot grants exactly the backend actions', () {
      final access = AccessControl.fromSnapshot(
        UserRole.cashier,
        PermissionSnapshot.fromJson(validPayload()),
      );

      expect(access.isAuthoritative, isTrue);
      expect(access.can('03', ModuleAction.create), isTrue);
      expect(access.can('03', ModuleAction.edit), isTrue);
      expect(access.can('03', ModuleAction.post), isFalse);
      expect(access.canView('05'), isFalse);
      expect(access.visibleModules.map((module) => module.code), ['03']);
    });

    test('missing snapshot fails closed for writes but keeps view hints', () {
      final access = AccessControl.fromSnapshot(UserRole.cashier, null);

      expect(access.isAuthoritative, isFalse);
      expect(access.canView('03'), isTrue);
      expect(access.can('03', ModuleAction.create), isFalse);
    });

    test('role-mismatched snapshot is rejected', () {
      final access = AccessControl.fromSnapshot(
        UserRole.accountingOfficer,
        PermissionSnapshot.fromJson(validPayload()),
      );

      expect(access.role, UserRole.accountingOfficer);
      expect(access.isAuthoritative, isFalse);
      expect(access.can('05', ModuleAction.approve), isFalse);
    });

    test('unknown roles have no navigation or actions', () {
      final access = AccessControl.fromSnapshot(null, null);

      expect(access.canBrowseModules, isFalse);
      expect(access.visibleModules, isEmpty);
      expect(access.can('03', ModuleAction.view), isFalse);
    });

    test('IT admin snapshot exposes no financial modules', () {
      final access = AccessControl.fromSnapshot(
        UserRole.itAdmin,
        PermissionSnapshot.fromJson({
          'role': 'itAdmin',
          'scope': {'type': 'single-branch'},
          'modules': {},
          'version': 1,
        }),
      );

      expect(access.isAuthoritative, isTrue);
      expect(access.canBrowseModules, isTrue);
      expect(access.visibleModules, isEmpty);
    });
  });
}
