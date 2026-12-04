import '../../features/auth/domain/entities/user_entity.dart';
import '../navigation/module_definition.dart';
import '../navigation/module_registry.dart';
import 'permission_snapshot.dart';

/// Module access used for navigation hints and rendering affordances.
///
/// The backend authorizes every request. This class exists so the mobile
/// client can hide modules and actions the signed-in role cannot use, and so a
/// deep link cannot bypass the visible navigation.
///
/// Two modes exist:
///
/// * [AccessControl.forRole] is a navigation hint built from the local role
///   matrix. It only grants `view`; every write action is denied.
/// * [AccessControl.fromSnapshot] is authoritative because it is built from the
///   backend permission snapshot. It grants exactly what the backend returned.
///
/// A missing, malformed, or role-mismatched snapshot therefore fails closed for
/// protected writes instead of silently trusting the local matrix.
class AccessControl {
  AccessControl._(
    this.role,
    this._grants, {
    required this.isAuthoritative,
  });

  factory AccessControl.forRole(UserRole? role) {
    if (role == null) {
      return AccessControl._(null, const {}, isAuthoritative: false);
    }
    final hints = _roleGrants[role] ?? const {};
    final viewOnly = <String, Set<ModuleAction>>{
      for (final entry in hints.entries)
        if (entry.value.contains(ModuleAction.view))
          entry.key: const {ModuleAction.view},
    };
    return AccessControl._(
      role,
      Map.unmodifiable(viewOnly),
      isAuthoritative: false,
    );
  }

  factory AccessControl.fromSnapshot(
    UserRole? role,
    PermissionSnapshot? snapshot,
  ) {
    if (role == null || snapshot == null || !snapshot.matchesRole(role)) {
      return AccessControl.forRole(role);
    }
    final grants = <String, Set<ModuleAction>>{
      for (final entry in snapshot.modules.entries)
        entry.key: Set.unmodifiable(entry.value),
    };
    return AccessControl._(
      role,
      Map.unmodifiable(grants),
      isAuthoritative: true,
    );
  }

  final UserRole? role;

  /// True only when these grants came from a validated backend snapshot.
  final bool isAuthoritative;

  final Map<String, Set<ModuleAction>> _grants;

  /// Navigation is allowed only for the six staff workspaces. Member and
  /// employee sessions keep their existing workspaces.
  bool get canBrowseModules =>
      role != null && role != UserRole.member && role != UserRole.employee;

  bool canView(String code) => can(code, ModuleAction.view);

  bool can(String code, ModuleAction action) {
    // Without an authoritative snapshot only read navigation is permitted.
    if (!isAuthoritative && action != ModuleAction.view) return false;
    return _grants[code]?.contains(action) ?? false;
  }

  Set<ModuleAction> actionsFor(String code) =>
      _grants[code] ?? const <ModuleAction>{};

  List<String> actionLabelsFor(String code) {
    final actions = actionsFor(code).toList()
      ..sort((a, b) => a.index.compareTo(b.index));
    if (actions.isEmpty) return const [];
    return actions.map((action) => action.label).toList();
  }

  List<ModuleDefinition> get visibleModules =>
      maisModules.where((module) => canView(module.code)).toList();

  /// Local navigation hints. These are intentionally not authoritative; the
  /// backend grant table in `backend/src/modules/auth/permissions.js` is the
  /// single source of truth. A divergence between the two is a defect.
  static final Map<UserRole, Map<String, Set<ModuleAction>>> _roleGrants = {
    UserRole.loanOfficer: {
      '01': {ModuleAction.view},
      '02': {ModuleAction.view, ModuleAction.edit},
      '06': {ModuleAction.view},
      '07': {ModuleAction.view, ModuleAction.edit},
      '08': {ModuleAction.view, ModuleAction.generate},
      '11': {ModuleAction.view, ModuleAction.create},
      '15': {ModuleAction.view, ModuleAction.edit},
    },
    UserRole.cashier: {
      '01': {ModuleAction.view},
      '02': {ModuleAction.view},
      '03': {ModuleAction.view, ModuleAction.create, ModuleAction.edit},
      '04': {ModuleAction.view, ModuleAction.create, ModuleAction.edit},
      '11': {ModuleAction.view, ModuleAction.post, ModuleAction.edit},
    },
    UserRole.bookkeepingOfficer: {
      '03': {ModuleAction.view, ModuleAction.verify},
      '04': {ModuleAction.view, ModuleAction.verify},
      '05': {
        ModuleAction.view,
        ModuleAction.create,
        ModuleAction.edit,
        ModuleAction.verify,
      },
      '10': {ModuleAction.view, ModuleAction.reconcile, ModuleAction.verify},
      '13': {ModuleAction.view, ModuleAction.reconcile, ModuleAction.verify},
    },
    UserRole.accountingOfficer: {
      '05': {
        ModuleAction.view,
        ModuleAction.approve,
        ModuleAction.post,
        ModuleAction.administer,
      },
      '06': {ModuleAction.view},
      '09': {ModuleAction.view},
      '10': {ModuleAction.view, ModuleAction.approve},
      '11': {ModuleAction.view, ModuleAction.approve},
      '12': {ModuleAction.view, ModuleAction.generate, ModuleAction.export},
      '13': {ModuleAction.view, ModuleAction.approve},
      '14': {ModuleAction.view, ModuleAction.generate, ModuleAction.verify},
    },
    UserRole.headAdmin: {
      '01': {ModuleAction.view},
      '02': {ModuleAction.view},
      '06': {ModuleAction.view},
      '07': {ModuleAction.view},
      '09': {ModuleAction.view},
      '12': {ModuleAction.view},
      '13': {ModuleAction.view},
      '14': {ModuleAction.view},
      '15': {ModuleAction.view, ModuleAction.approve},
    },
    UserRole.itAdmin: const {},
    UserRole.member: const {},
    UserRole.employee: const {},
  };
}
