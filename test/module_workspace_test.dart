import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mais_coop_app/core/authorization/access_control.dart';
import 'package:mais_coop_app/core/authorization/permission_snapshot.dart';
import 'package:mais_coop_app/core/navigation/module_definition.dart';
import 'package:mais_coop_app/core/navigation/module_registry.dart';
import 'package:mais_coop_app/features/auth/domain/entities/user_entity.dart';
import 'package:mais_coop_app/features/workspace/data/module_data_service.dart';
import 'package:mais_coop_app/features/workspace/data/module_models.dart';
import 'package:mais_coop_app/features/workspace/presentation/screens/module_catalogue_screen.dart';
import 'package:mais_coop_app/features/workspace/presentation/screens/module_workspace_screen.dart';

void main() {
  group('module registry', () {
    test('contains all fifteen legacy modules with unique codes', () {
      expect(maisModules, hasLength(15));
      expect(maisModules.map((module) => module.code).toSet(), hasLength(15));
      expect(
        maisModules.map((module) => module.routeSegment).toSet(),
        hasLength(15),
      );
    });

    test('search finds a module by number, acronym, and name', () {
      expect(searchModules('03').single.acronym, 'VTX');
      expect(searchModules('3').single.code, '03');
      expect(searchModules('VTX').single.code, '03');
      expect(moduleBySegment('vtx')?.name, 'Voucher Transaction Explorer');
      expect(searchModules('Bank Recon').single.code, '10');
      expect(searchModules('loan'), isNotEmpty);
    });
  });

  group('access control', () {
    test('member and employee sessions cannot browse modules', () {
      expect(AccessControl.forRole(UserRole.member).canBrowseModules, isFalse);
      expect(
        AccessControl.forRole(UserRole.employee).canBrowseModules,
        isFalse,
      );
      expect(AccessControl.forRole(null).visibleModules, isEmpty);
    });

    test('static role hints never authorize protected writes', () {
      final access = AccessControl.forRole(UserRole.cashier);
      expect(access.canBrowseModules, isTrue);
      expect(access.isAuthoritative, isFalse);
      expect(access.canView('03'), isTrue);
      expect(access.can('03', ModuleAction.create), isFalse);
      expect(access.can('03', ModuleAction.edit), isFalse);
      expect(access.canView('05'), isFalse);
    });

    test('backend snapshot grants the cashier treasury write actions', () {
      final access = AccessControl.fromSnapshot(
        UserRole.cashier,
        _snapshot(UserRole.cashier, {
          '03': {ModuleAction.view, ModuleAction.create, ModuleAction.edit},
        }),
      );
      expect(access.isAuthoritative, isTrue);
      expect(access.canView('03'), isTrue);
      expect(access.can('03', ModuleAction.create), isTrue);
      expect(access.can('03', ModuleAction.edit), isTrue);
      expect(access.canView('05'), isFalse);
    });

    test('accounting officer keeps approval separation from bookkeeping', () {
      final accounting = AccessControl.fromSnapshot(
        UserRole.accountingOfficer,
        _snapshot(UserRole.accountingOfficer, {
          '05': {
            ModuleAction.view,
            ModuleAction.approve,
            ModuleAction.post,
            ModuleAction.administer,
          },
          '10': {ModuleAction.view, ModuleAction.approve},
        }),
      );
      final bookkeeping = AccessControl.fromSnapshot(
        UserRole.bookkeepingOfficer,
        _snapshot(UserRole.bookkeepingOfficer, {
          '05': {
            ModuleAction.view,
            ModuleAction.create,
            ModuleAction.edit,
            ModuleAction.verify,
          },
          '10': {
            ModuleAction.view,
            ModuleAction.reconcile,
            ModuleAction.verify,
          },
        }),
      );

      expect(accounting.can('05', ModuleAction.approve), isTrue);
      expect(accounting.can('05', ModuleAction.verify), isFalse);

      expect(bookkeeping.can('05', ModuleAction.verify), isTrue);
      expect(bookkeeping.can('05', ModuleAction.approve), isFalse);
      expect(bookkeeping.can('05', ModuleAction.post), isFalse);

      expect(accounting.can('10', ModuleAction.approve), isTrue);
      expect(bookkeeping.can('10', ModuleAction.reconcile), isTrue);
      expect(bookkeeping.can('10', ModuleAction.approve), isFalse);
    });

    test('a snapshot for another role falls back to view-only hints', () {
      final access = AccessControl.fromSnapshot(
        UserRole.accountingOfficer,
        _snapshot(UserRole.cashier, {
          '03': {ModuleAction.view, ModuleAction.create},
        }),
      );
      expect(access.isAuthoritative, isFalse);
      expect(access.can('03', ModuleAction.create), isFalse);
    });

    test('IT admin has no financial module grants', () {
      final access = AccessControl.fromSnapshot(
        UserRole.itAdmin,
        _snapshot(UserRole.itAdmin, const {}),
      );
      expect(access.canBrowseModules, isTrue);
      expect(access.isAuthoritative, isTrue);
      expect(access.visibleModules, isEmpty);
    });
  });

  testWidgets('catalogue hides modules the role cannot view', (tester) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(home: ModuleCatalogueScreen(role: UserRole.cashier)),
    );
    await tester.pumpAndSettle();

    expect(find.text('Module catalogue'), findsOneWidget);
    expect(find.text('VTX'), findsOneWidget);
    expect(find.text('Voucher Transaction Explorer'), findsOneWidget);
    // GLTX (05) is not granted to the cashier role.
    expect(find.text('GLTX'), findsNothing);
    expect(find.text('G/L Transaction Explorer'), findsNothing);
  });

  testWidgets('catalogue search filters by acronym', (tester) async {
    tester.view.physicalSize = const Size(800, 2000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(
      const MaterialApp(home: ModuleCatalogueScreen(role: UserRole.cashier)),
    );
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextField), 'VTX');
    await tester.pumpAndSettle();

    expect(find.text('Voucher Transaction Explorer'), findsOneWidget);
    expect(find.text('Member Accounts Explorer'), findsNothing);
  });

  testWidgets('workspace renders KPIs, paging, search, and record detail', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 4200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    final records = List.generate(30, (index) {
      final number = index + 1;
      return ModuleRecord(
        id: 'LOAN-$number',
        title: 'Member $number',
        subtitle: 'Short-term Loan · Loan LOAN-$number',
        amountLabel: 'Remaining balance',
        amountValue: 1000.0 + index,
        amountDisplay: 'PHP ${(1000 + index).toStringAsFixed(2)}',
        status: index.isEven ? 'Active' : 'Overdue',
        dateDisplay: 'Jan 1, 2026',
        dateValue: DateTime(2026, 1, 1),
        fields: {
          'Loan ID': 'LOAN-$number',
          'Status': index.isEven ? 'Active' : 'Overdue',
        },
      );
    });
    final snapshot = ModuleSnapshot(
      kpis: const [
        ModuleKpi(label: 'Active loans', value: '24'),
        ModuleKpi(label: 'Outstanding loans', value: 'PHP 500,000.00'),
      ],
      records: records,
      retrievedAt: DateTime(2026, 1, 1),
      dataNote: 'Source: cooperative loan records.',
    );

    await tester.pumpWidget(
      MaterialApp(
        home: ModuleWorkspaceScreen(
          module: moduleByCode('06')!,
          role: UserRole.loanOfficer,
          dataService: _FakeModuleDataService(snapshot),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Active loans'), findsOneWidget);
    expect(find.text('Outstanding loans'), findsOneWidget);
    expect(find.text('Showing 25 of 30 matching records'), findsOneWidget);
    expect(find.text('Load 5 more'), findsOneWidget);

    await tester.tap(find.text('Load 5 more'));
    await tester.pump();
    expect(find.text('Showing 30 of 30 matching records'), findsOneWidget);
    expect(find.text('Load 5 more'), findsNothing);

    await tester.enterText(find.byType(TextField), 'Member 1');
    await tester.pump();
    expect(find.text('Showing 11 of 11 matching records'), findsOneWidget);

    await tester.tap(find.byTooltip('Clear search'));
    await tester.pump();
    expect(find.text('Showing 25 of 30 matching records'), findsOneWidget);

    await tester.tap(find.text('Member 1'));
    await tester.pumpAndSettle();
    expect(find.text('Record details'), findsOneWidget);
    expect(find.text('LOAN-1'), findsWidgets);
  });

  testWidgets('unavailable module shows an honest service state', (
    tester,
  ) async {
    final bankRecon = moduleByCode('10')!;
    await tester.pumpWidget(
      MaterialApp(
        home: ModuleWorkspaceScreen(
          module: bankRecon,
          role: UserRole.accountingOfficer,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Service not yet available'), findsOneWidget);
    expect(find.textContaining('No sample balances'), findsOneWidget);
    expect(find.text('PHP 0.00'), findsNothing);
  });

  testWidgets('denied module shows an access state instead of data', (
    tester,
  ) async {
    final gltx = moduleByCode('05')!;
    await tester.pumpWidget(
      MaterialApp(
        home: ModuleWorkspaceScreen(module: gltx, role: UserRole.cashier),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Access not assigned'), findsOneWidget);
    expect(find.text('Service not yet available'), findsNothing);
  });
}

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

class _FakeModuleDataService extends ModuleDataService {
  const _FakeModuleDataService(this.snapshot);

  final ModuleSnapshot snapshot;

  @override
  Future<ModuleSnapshot> load(
    ModuleDefinition module, {
    String search = '',
    int limit = 100,
  }) async => snapshot;
}
