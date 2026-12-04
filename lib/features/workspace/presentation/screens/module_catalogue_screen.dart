import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../app/dependency_injection.dart';
import '../../../../app/presentation/theme.dart';
import '../../../../core/authorization/access_control.dart';
import '../../../../core/authorization/permission_gate.dart';
import '../../../../core/navigation/module_definition.dart';
import '../../../../core/navigation/module_registry.dart';
import '../../../../core/network/permissions_service.dart';
import '../../../../core/presentation/widgets/module_catalogue_tile.dart';
import '../../../../core/presentation/widgets/module_ui.dart';
import '../../../../features/auth/domain/entities/user_entity.dart';
import '../../../../features/auth/domain/repositories/auth_repository.dart';
import '../../../../shared/widgets/coop_empty_state.dart';

class ModuleCatalogueScreen extends StatefulWidget {
  const ModuleCatalogueScreen({super.key, this.role});

  /// Optional role for tests and previews. Production resolves the role from
  /// the authenticated session.
  final UserRole? role;

  @override
  State<ModuleCatalogueScreen> createState() => _ModuleCatalogueScreenState();
}

class _ModuleCatalogueScreenState extends State<ModuleCatalogueScreen> {
  final TextEditingController _searchController = TextEditingController();
  UserRole? _role;
  AccessControl? _access;
  ModuleDomain? _domain;
  String _query = '';
  String? _degradedReason;
  bool _sessionExpired = false;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    if (widget.role != null) {
      _applyRole(widget.role);
    } else {
      _resolveAccess();
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _applyRole(UserRole? role) {
    _role = role;
    // Test and preview path: local hint only, protected actions stay denied.
    _access = AccessControl.forRole(role);
    _loading = false;
  }

  Future<void> _resolveAccess() async {
    final role = await getIt<AuthRepository>().getCurrentRole();
    if (!mounted) return;
    if (role == null) {
      setState(() => _applyRole(null));
      return;
    }
    final PermissionResolution resolution = await getIt<PermissionsService>()
        .resolveAccess(role);
    if (!mounted) return;
    setState(() {
      _role = role;
      _access = resolution.access;
      _degradedReason = resolution.degradedReason;
      _sessionExpired = resolution.sessionExpired;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppTheme.bgCanvas,
      appBar: MaisAppBar(
        title: 'Module catalogue',
        subtitle: _role == null ? 'Staff workspace' : _role!.displayName,
      ),
      body: _loading
          ? const _CatalogueLoading()
          : _role == null
          ? const CoopEmptyState(
              icon: Icons.lock_outline,
              title: 'Sign in required',
              message:
                  'The module catalogue is available inside an authenticated '
                  'staff session.',
            )
          : _buildCatalogue(_access!),
    );
  }

  Widget _buildCatalogue(AccessControl access) {
    final visible = access.visibleModules;
    final matchedCodes = _query.trim().isEmpty
        ? visible.map((module) => module.code).toSet()
        : searchModules(_query).map((module) => module.code).toSet();
    final filtered = visible
        .where((module) => matchedCodes.contains(module.code))
        .where((module) => _domain == null || module.domain == _domain)
        .toList();

    return SafeArea(
      top: false,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
        children: [
          _WorkspaceBanner(
            roleName: _role!.displayName,
            moduleCount: visible.length,
            isItAdmin: _role == UserRole.itAdmin,
          ),
          if (_degradedReason != null) ...[
            const SizedBox(height: 12),
            PermissionDegradedNotice(
              message: _degradedReason!,
              sessionExpired: _sessionExpired,
            ),
          ],
          const SizedBox(height: 16),
          const Text(
            'Search modules',
            style: TextStyle(
              fontFamily: AppTheme.fontBody,
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          TextField(
            controller: _searchController,
            onChanged: (value) => setState(() => _query = value),
            textInputAction: TextInputAction.search,
            style: const TextStyle(
              fontFamily: AppTheme.fontBody,
              fontSize: 16,
              color: AppTheme.textPrimary,
            ),
            decoration: InputDecoration(
              hintText: 'Try 03, VTX, or Voucher',
              hintStyle: const TextStyle(
                fontFamily: AppTheme.fontBody,
                fontSize: 14,
                color: AppTheme.textTertiary,
              ),
              prefixIcon: const Icon(
                Icons.search,
                size: 20,
                color: AppTheme.textTertiary,
              ),
              suffixIcon: _query.isEmpty
                  ? null
                  : IconButton(
                      tooltip: 'Clear module search',
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _query = '');
                      },
                      icon: const Icon(Icons.close, size: 18),
                    ),
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 38,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: [
                _DomainChip(
                  label: 'All modules',
                  selected: _domain == null,
                  onSelected: () => setState(() => _domain = null),
                ),
                for (final domain in ModuleDomain.values)
                  _DomainChip(
                    label: domain.label,
                    selected: _domain == domain,
                    onSelected: () => setState(() => _domain = domain),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if (filtered.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 24),
              child: CoopEmptyState(
                icon: Icons.search_off,
                title: visible.isEmpty
                    ? 'No financial modules assigned'
                    : 'No modules found',
                message: visible.isEmpty
                    ? (_role == UserRole.itAdmin
                          ? 'IT Admin has no financial module permissions. '
                                'System administration stays separate from '
                                'financial records.'
                          : 'No financial modules are assigned to your role.')
                    : 'Try a module code such as 03, an acronym such as VTX, '
                          'or a module name.',
                actionLabel: visible.isEmpty ? null : 'Clear filters',
                onAction: visible.isEmpty
                    ? null
                    : () {
                        _searchController.clear();
                        setState(() {
                          _query = '';
                          _domain = null;
                        });
                      },
              ),
            )
          else
            for (final domain in ModuleDomain.values)
              if (filtered.any((module) => module.domain == domain)) ...[
                _DomainHeader(
                  domain: domain,
                  count: filtered
                      .where((module) => module.domain == domain)
                      .length,
                ),
                const SizedBox(height: 8),
                for (final module in filtered.where(
                  (module) => module.domain == domain,
                ))
                  ModuleCatalogueTile(
                    module: module,
                    accessLabels: access.actionLabelsFor(module.code),
                    onTap: () =>
                        context.push('/modules/${module.routeSegment}'),
                  ),
                const SizedBox(height: 8),
              ],
          const SizedBox(height: 8),
          const Text(
            'Module visibility follows your role and effective permissions. '
            'The backend still authorizes every request.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppTheme.fontBody,
              fontSize: 11,
              height: 1.5,
              color: AppTheme.textTertiary,
            ),
          ),
        ],
      ),
    );
  }
}

class _WorkspaceBanner extends StatelessWidget {
  const _WorkspaceBanner({
    required this.roleName,
    required this.moduleCount,
    required this.isItAdmin,
  });

  final String roleName;
  final int moduleCount;
  final bool isItAdmin;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.brandPrimaryTint,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.brandPrimaryBorder),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: AppTheme.surfacePrimary,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.brandPrimaryBorder),
            ),
            child: const Icon(
              Icons.space_dashboard_outlined,
              size: 22,
              color: AppTheme.brandSecondary,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$roleName workspace',
                  style: const TextStyle(
                    fontFamily: AppTheme.fontHeading,
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  isItAdmin
                      ? 'Financial modules are not assigned to IT Admin.'
                      : '$moduleCount of 15 modules available to your role.',
                  style: const TextStyle(
                    fontFamily: AppTheme.fontBody,
                    fontSize: 12,
                    height: 1.5,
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

class _DomainChip extends StatelessWidget {
  const _DomainChip({
    required this.label,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: selected,
        onSelected: (_) => onSelected(),
        showCheckmark: false,
        selectedColor: AppTheme.brandPrimaryTint,
        backgroundColor: AppTheme.surfacePrimary,
        side: BorderSide(
          color: selected ? AppTheme.brandSecondary : AppTheme.borderSubtle,
        ),
        labelStyle: TextStyle(
          fontFamily: AppTheme.fontBody,
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: selected ? AppTheme.textPrimary : AppTheme.textSecondary,
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }
}

class _DomainHeader extends StatelessWidget {
  const _DomainHeader({required this.domain, required this.count});

  final ModuleDomain domain;
  final int count;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Text(
            domain.label,
            style: const TextStyle(
              fontFamily: AppTheme.fontHeading,
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AppTheme.textPrimary,
            ),
          ),
        ),
        Text(
          '$count',
          style: const TextStyle(
            fontFamily: AppTheme.fontBody,
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppTheme.textTertiary,
          ),
        ),
      ],
    );
  }
}

class _CatalogueLoading extends StatelessWidget {
  const _CatalogueLoading();

  @override
  Widget build(BuildContext context) {
    return const SafeArea(
      top: false,
      child: Padding(
        padding: EdgeInsets.all(16),
        child: LoadingSkeleton(
          label: 'Loading your module catalogue',
          itemCount: 3,
        ),
      ),
    );
  }
}
