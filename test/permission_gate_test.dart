import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mais_coop_app/core/authorization/access_control.dart';
import 'package:mais_coop_app/core/authorization/permission_gate.dart';
import 'package:mais_coop_app/core/authorization/permission_snapshot.dart';
import 'package:mais_coop_app/core/navigation/module_definition.dart';
import 'package:mais_coop_app/features/auth/domain/entities/user_entity.dart';

PermissionSnapshot _snapshot(
  UserRole role,
  Map<String, Set<ModuleAction>> modules,
) {
  return PermissionSnapshot(
    role: role.name,
    scopeType: 'single-branch',
    modules: modules,
    version: 1,
  );
}

Widget _wrap(Widget child) => MaterialApp(home: Scaffold(body: child));

void main() {
  testWidgets('static role hints cannot reveal a write affordance', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        PermissionGate(
          access: AccessControl.forRole(UserRole.cashier),
          moduleCode: '03',
          action: ModuleAction.create,
          child: const Text('Encode voucher'),
        ),
      ),
    );

    expect(find.text('Encode voucher'), findsNothing);
  });

  testWidgets('authoritative snapshot reveals a granted action', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        PermissionGate(
          access: AccessControl.fromSnapshot(
            UserRole.cashier,
            _snapshot(UserRole.cashier, {
              '03': {ModuleAction.view, ModuleAction.create},
            }),
          ),
          moduleCode: '03',
          action: ModuleAction.create,
          child: const Text('Encode voucher'),
        ),
      ),
    );

    expect(find.text('Encode voucher'), findsOneWidget);
  });

  testWidgets('null access fails closed and renders the fallback', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        PermissionGate(
          access: null,
          moduleCode: '03',
          action: ModuleAction.view,
          fallback: const Text('Unavailable'),
          child: const Text('Encode voucher'),
        ),
      ),
    );

    expect(find.text('Encode voucher'), findsNothing);
    expect(find.text('Unavailable'), findsOneWidget);
  });

  testWidgets('degraded notice explains the view-only state', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const PermissionDegradedNotice(
          message: 'The permission service is unreachable.',
        ),
      ),
    );

    expect(find.text('View-only permissions'), findsOneWidget);
    expect(
      find.textContaining('Protected actions stay disabled'),
      findsOneWidget,
    );
  });

  testWidgets('expired session notice prompts a new sign in', (tester) async {
    await tester.pumpWidget(
      _wrap(
        const PermissionDegradedNotice(
          message: 'Your session has expired.',
          sessionExpired: true,
        ),
      ),
    );

    expect(find.text('Session expired'), findsOneWidget);
    expect(find.textContaining('Sign in again'), findsOneWidget);
  });
}
