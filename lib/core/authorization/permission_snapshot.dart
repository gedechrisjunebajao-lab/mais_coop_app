import '../../features/auth/domain/entities/user_entity.dart';
import '../navigation/module_definition.dart';
import '../navigation/module_registry.dart';

/// Thrown when the backend permission payload cannot be trusted.
class PermissionFormatException implements Exception {
  const PermissionFormatException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Immutable effective-permission snapshot returned by the backend.
///
/// The snapshot is the only source of protected action authorization on the
/// device. The static role matrix in AccessControl remains a navigation hint
/// only and never grants writes when this snapshot is missing or invalid.
class PermissionSnapshot {
  const PermissionSnapshot({
    required this.role,
    required this.scopeType,
    required this.modules,
    required this.version,
  });

  final String role;
  final String scopeType;
  final Map<String, Set<ModuleAction>> modules;
  final int version;

  /// Maps the backend role name to the local role enum. Unknown or
  /// non-workspace roles resolve to null.
  UserRole? get userRole {
    for (final value in UserRole.values) {
      if (value.name == role) return value;
    }
    return null;
  }

  bool canView(String moduleCode) => can(moduleCode, ModuleAction.view);

  bool can(String moduleCode, ModuleAction action) =>
      modules[moduleCode]?.contains(action) ?? false;

  Set<ModuleAction> actionsFor(String moduleCode) =>
      modules[moduleCode] ?? const <ModuleAction>{};

  bool matchesRole(UserRole role) => this.role == role.name;

  /// Parses and validates the backend contract. Any malformed shape throws so
  /// the caller can fail closed instead of silently granting access.
  factory PermissionSnapshot.fromJson(Map<String, dynamic> json) {
    final roleValue = json['role'];
    if (roleValue is! String || roleValue.trim().isEmpty) {
      throw const PermissionFormatException(
        'The permission response did not include a role.',
      );
    }

    final versionValue = json['version'];
    if (versionValue is! num) {
      throw const PermissionFormatException(
        'The permission response did not include a valid version.',
      );
    }

    final scopeValue = json['scope'];
    if (scopeValue is! Map) {
      throw const PermissionFormatException(
        'The permission response did not include a scope.',
      );
    }
    final scopeType = scopeValue['type'];
    if (scopeType is! String || scopeType.trim().isEmpty) {
      throw const PermissionFormatException(
        'The permission scope type is invalid.',
      );
    }

    final rawModules = json['modules'];
    if (rawModules is! Map) {
      throw const PermissionFormatException(
        'The permission response did not include module grants.',
      );
    }

    final knownCodes = maisModules.map((module) => module.code).toSet();
    final modules = <String, Set<ModuleAction>>{};
    for (final entry in rawModules.entries) {
      final code = entry.key.toString();
      final rawActions = entry.value;
      if (rawActions is! Map) {
        throw PermissionFormatException(
          'Module $code did not contain a grant map.',
        );
      }
      if (!knownCodes.contains(code)) continue;

      final actions = <ModuleAction>{};
      for (final action in ModuleAction.values) {
        final value = rawActions[action.name];
        if (value == null) continue;
        if (value is! bool) {
          throw PermissionFormatException(
            'Module $code action ${action.name} is not a boolean.',
          );
        }
        if (value) actions.add(action);
      }
      if (actions.isNotEmpty) modules[code] = actions;
    }

    return PermissionSnapshot(
      role: roleValue.trim(),
      scopeType: scopeType.trim(),
      modules: Map.unmodifiable(modules),
      version: versionValue.toInt(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'role': role,
      'scope': {'type': scopeType},
      'modules': {
        for (final code in modules.keys)
          code: {
            for (final action in ModuleAction.values)
              action.name: can(code, action),
          },
      },
      'version': version,
    };
  }
}
