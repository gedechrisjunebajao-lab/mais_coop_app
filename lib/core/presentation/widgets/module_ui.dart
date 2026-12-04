import 'package:flutter/material.dart';

import '../../navigation/module_definition.dart';
import '../../../app/presentation/theme.dart';

class MaisAppBar extends StatelessWidget implements PreferredSizeWidget {
  const MaisAppBar({
    super.key,
    required this.title,
    this.subtitle,
    this.actions,
    this.leading,
    this.automaticallyImplyLeading = true,
  });

  final String title;
  final String? subtitle;
  final List<Widget>? actions;
  final Widget? leading;
  final bool automaticallyImplyLeading;

  double get _toolbarHeight => subtitle == null ? 56 : 64;

  @override
  Size get preferredSize => Size.fromHeight(_toolbarHeight + 1);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: AppTheme.surfacePrimary,
      foregroundColor: AppTheme.textPrimary,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      toolbarHeight: _toolbarHeight,
      automaticallyImplyLeading: automaticallyImplyLeading,
      leading: leading,
      titleSpacing: 16,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: AppTheme.fontHeading,
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: AppTheme.textPrimary,
            ),
          ),
          if (subtitle != null)
            Text(
              subtitle!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: AppTheme.fontBody,
                fontSize: 12,
                fontWeight: FontWeight.w400,
                color: AppTheme.textSecondary,
              ),
            ),
        ],
      ),
      actions: actions,
      bottom: const PreferredSize(
        preferredSize: Size.fromHeight(1),
        child: SizedBox(
          height: 1,
          child: ColoredBox(color: AppTheme.borderSubtle),
        ),
      ),
    );
  }
}

enum StatusTone { success, warning, error, info, neutral }

StatusTone statusToneFor(String? status) {
  final value = status?.trim().toLowerCase() ?? '';
  if (value.isEmpty) return StatusTone.neutral;
  if (const {
    'active',
    'approved',
    'posted',
    'paid',
    'completed',
    'verified',
    'eligible',
    'released',
    'closed',
  }.contains(value)) {
    return StatusTone.success;
  }
  if (const {
    'overdue',
    'declined',
    'rejected',
    'cancelled',
    'canceled',
    'failed',
    'returned',
    'bounced',
  }.contains(value)) {
    return StatusTone.error;
  }
  if (const {
    'pending',
    'submitted',
    'pending review',
    'under review',
    'under evaluation',
    'for verification',
    'for pre-audit',
    'for final approval',
    'for release',
    'returned for correction',
    'incomplete',
    'draft',
    'unposted',
  }.contains(value)) {
    return StatusTone.warning;
  }
  return StatusTone.info;
}

class StatusChip extends StatelessWidget {
  const StatusChip({super.key, required this.status});

  final String status;

  @override
  Widget build(BuildContext context) {
    final tone = statusToneFor(status);
    final (foreground, background) = switch (tone) {
      StatusTone.success => (const Color(0xFF216B2B), const Color(0xFFEAF6E8)),
      StatusTone.warning => (const Color(0xFF795000), const Color(0xFFFFF4D6)),
      StatusTone.error => (const Color(0xFFA52B2B), const Color(0xFFFCEAEA)),
      StatusTone.info => (const Color(0xFF315B46), const Color(0xFFEAF2EC)),
      StatusTone.neutral => (const Color(0xFF4C5549), const Color(0xFFF1F3F0)),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: foreground,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              status,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: AppTheme.fontBody,
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: foreground,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class KpiSummaryCard extends StatelessWidget {
  const KpiSummaryCard({
    super.key,
    required this.label,
    required this.value,
    this.detail,
  });

  final String label;
  final String value;
  final String? detail;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.surfacePrimary,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontFamily: AppTheme.fontBody,
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            value,
            maxLines: 2,
            style: const TextStyle(
              fontFamily: AppTheme.fontHeading,
              fontSize: 22,
              height: 1.15,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
            ),
          ),
          if (detail != null) ...[
            const SizedBox(height: 4),
            Text(
              detail!,
              style: const TextStyle(
                fontFamily: AppTheme.fontBody,
                fontSize: 12,
                color: AppTheme.textTertiary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class ModuleHeader extends StatelessWidget {
  const ModuleHeader({
    super.key,
    required this.module,
    required this.accessLabels,
  });

  final ModuleDefinition module;
  final List<String> accessLabels;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.brandPrimaryTint,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.brandPrimaryBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppTheme.surfacePrimary,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppTheme.brandPrimaryBorder),
                ),
                child: Text(
                  module.code,
                  style: const TextStyle(
                    fontFamily: AppTheme.fontHeading,
                    fontSize: 19,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.brandSecondary,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${module.acronym} · ${module.domain.label}',
                      style: const TextStyle(
                        fontFamily: AppTheme.fontBody,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.brandSecondary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      module.name,
                      style: const TextStyle(
                        fontFamily: AppTheme.fontHeading,
                        fontSize: 18,
                        height: 1.2,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            module.purpose,
            style: const TextStyle(
              fontFamily: AppTheme.fontBody,
              fontSize: 13,
              height: 1.5,
              color: AppTheme.textSecondary,
            ),
          ),
          if (accessLabels.isNotEmpty) ...[
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final label in accessLabels)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.surfacePrimary,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppTheme.brandPrimaryBorder),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.verified_user_outlined,
                          size: 13,
                          color: AppTheme.brandSecondary,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          label,
                          style: const TextStyle(
                            fontFamily: AppTheme.fontBody,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class ConnectionStatusIndicator extends StatelessWidget {
  const ConnectionStatusIndicator({super.key, this.online = true, this.label});

  final bool online;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final color = online ? const Color(0xFF216B2B) : const Color(0xFFA52B2B);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 7,
          height: 7,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            label ?? (online ? 'Live data' : 'Offline'),
            style: TextStyle(
              fontFamily: AppTheme.fontBody,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: color,
            ),
          ),
        ),
      ],
    );
  }
}

class LoadingSkeleton extends StatelessWidget {
  const LoadingSkeleton({
    super.key,
    this.label = 'Loading module records',
    this.itemCount = 4,
  });

  final String label;
  final int itemCount;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var index = 0; index < itemCount; index++) ...[
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: AppTheme.surfacePrimary,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppTheme.borderSubtle),
            ),
            child: const Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _SkeletonBar(widthFactor: 0.55, height: 14),
                SizedBox(height: 10),
                _SkeletonBar(widthFactor: 0.35, height: 10),
                SizedBox(height: 14),
                _SkeletonBar(widthFactor: 0.7, height: 10),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
        const SizedBox(height: 6),
        Center(
          child: Text(
            label,
            style: const TextStyle(
              fontFamily: AppTheme.fontBody,
              fontSize: 12,
              color: AppTheme.textTertiary,
            ),
          ),
        ),
      ],
    );
  }
}

class _SkeletonBar extends StatelessWidget {
  const _SkeletonBar({required this.widthFactor, required this.height});

  final double widthFactor;
  final double height;

  @override
  Widget build(BuildContext context) {
    return FractionallySizedBox(
      alignment: Alignment.centerLeft,
      widthFactor: widthFactor,
      child: Container(
        height: height,
        decoration: BoxDecoration(
          color: const Color(0xFFEEF1EC),
          borderRadius: BorderRadius.circular(6),
        ),
      ),
    );
  }
}

class ErrorStateView extends StatelessWidget {
  const ErrorStateView({
    super.key,
    required this.message,
    required this.onRetry,
    this.title = 'Could not load records',
  });

  final String title;
  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.cloud_off_outlined,
              size: 40,
              color: AppTheme.brandSecondary,
            ),
            const SizedBox(height: 12),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: AppTheme.fontHeading,
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              message,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: AppTheme.fontBody,
                fontSize: 13,
                height: 1.5,
                color: AppTheme.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('Try again'),
            ),
          ],
        ),
      ),
    );
  }
}

class PermissionAwareAction extends StatelessWidget {
  const PermissionAwareAction({
    super.key,
    required this.allowed,
    required this.child,
    this.fallback,
  });

  final bool allowed;
  final Widget child;
  final Widget? fallback;

  @override
  Widget build(BuildContext context) {
    if (allowed) return child;
    return fallback ?? const SizedBox.shrink();
  }
}
