import 'package:flutter/material.dart';

import '../../app/presentation/theme.dart';
import '../navigation/module_definition.dart';
import 'access_control.dart';

/// Renders [child] only when [access] grants [action] for [moduleCode].
///
/// A null or non-authoritative [AccessControl] never authorizes a protected
/// action, so a missing permission snapshot fails closed instead of falling
/// back to the local role matrix.
class PermissionGate extends StatelessWidget {
  const PermissionGate({
    super.key,
    required this.access,
    required this.moduleCode,
    required this.action,
    required this.child,
    this.fallback,
  });

  final AccessControl? access;
  final String moduleCode;
  final ModuleAction action;
  final Widget child;
  final Widget? fallback;

  @override
  Widget build(BuildContext context) {
    final allowed = access?.can(moduleCode, action) ?? false;
    if (!allowed) return fallback ?? const SizedBox.shrink();
    return child;
  }
}

/// Non-blocking notice shown when the backend permission snapshot could not be
/// loaded. Read navigation may continue from the local hint but protected
/// actions stay hidden.
class PermissionDegradedNotice extends StatelessWidget {
  const PermissionDegradedNotice({
    super.key,
    required this.message,
    this.sessionExpired = false,
  });

  final String message;
  final bool sessionExpired;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceSecondary,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderSubtle),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.lock_outline,
            size: 18,
            color: AppTheme.brandSecondary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  sessionExpired
                      ? 'Session expired'
                      : 'View-only permissions',
                  style: const TextStyle(
                    fontFamily: AppTheme.fontBody,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  sessionExpired
                      ? 'Sign in again to restore effective permissions.'
                      : '$message Protected actions stay disabled until the '
                            'backend permission snapshot is available.',
                  style: const TextStyle(
                    fontFamily: AppTheme.fontBody,
                    fontSize: 12,
                    height: 1.45,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
