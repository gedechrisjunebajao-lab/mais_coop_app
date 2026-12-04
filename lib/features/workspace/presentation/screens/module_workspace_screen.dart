import 'package:flutter/material.dart';

import '../../../../app/dependency_injection.dart';
import '../../../../app/presentation/theme.dart';
import '../../../../core/authorization/access_control.dart';
import '../../../../core/authorization/permission_gate.dart';
import '../../../../core/formatting/display_format.dart';
import '../../../../core/navigation/module_definition.dart';
import '../../../../core/network/permissions_service.dart';
import '../../../../core/presentation/widgets/module_ui.dart';
import '../../../../core/presentation/widgets/record_filter_sheet.dart';
import '../../../../core/presentation/widgets/record_list_tile.dart';
import '../../../../core/presentation/widgets/search_filter_bar.dart';
import '../../../../shared/widgets/coop_empty_state.dart';
import '../../../auth/domain/entities/user_entity.dart';
import '../../../auth/domain/repositories/auth_repository.dart';
import '../../data/module_data_service.dart';
import '../../data/module_models.dart';
import 'module_record_detail_screen.dart';

class ModuleWorkspaceScreen extends StatefulWidget {
  const ModuleWorkspaceScreen({
    super.key,
    required this.module,
    this.role,
    this.dataService = const ModuleDataService(),
  });

  final ModuleDefinition module;

  /// Optional role for tests and previews. Production resolves the role from
  /// the authenticated session.
  final UserRole? role;

  /// Injectable reader for widget tests. Production uses the cooperative API.
  final ModuleDataService dataService;

  @override
  State<ModuleWorkspaceScreen> createState() => _ModuleWorkspaceScreenState();
}

class _ModuleWorkspaceScreenState extends State<ModuleWorkspaceScreen> {
  final TextEditingController _searchController = TextEditingController();

  AccessControl? _access;
  ModuleSnapshot? _snapshot;
  Object? _error;
  String _query = '';
  String _serverSearch = '';
  String? _statusFilter;
  RecordSort _sort = RecordSort.newest;
  static const int _pageSize = 25;
  int _visibleCount = _pageSize;
  int _loadToken = 0;
  bool _loading = true;
  bool _accessDenied = false;
  String? _degradedReason;
  bool _sessionExpired = false;

  @override
  void initState() {
    super.initState();
    _bootstrap();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _bootstrap() async {
    late final AccessControl access;
    String? degradedReason;
    var sessionExpired = false;

    if (widget.role != null) {
      // Test and preview path: local view hint only.
      access = AccessControl.forRole(widget.role);
    } else {
      final role = await getIt<AuthRepository>().getCurrentRole();
      if (role == null) {
        if (!mounted) return;
        setState(() {
          _access = AccessControl.forRole(null);
          _accessDenied = true;
          _loading = false;
        });
        return;
      }
      final resolution = await getIt<PermissionsService>().resolveAccess(role);
      access = resolution.access;
      degradedReason = resolution.degradedReason;
      sessionExpired = resolution.sessionExpired;
    }

    if (!access.canView(widget.module.code)) {
      if (!mounted) return;
      setState(() {
        _access = access;
        _degradedReason = degradedReason;
        _sessionExpired = sessionExpired;
        _accessDenied = true;
        _loading = false;
      });
      return;
    }
    if (!mounted) return;
    setState(() {
      _access = access;
      _degradedReason = degradedReason;
      _sessionExpired = sessionExpired;
    });
    await _load();
  }

  Future<void> _load({bool showSkeleton = true}) async {
    final token = ++_loadToken;
    if (showSkeleton && mounted) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final snapshot = await widget.dataService.load(
        widget.module,
        search: _serverSearch,
      );
      if (!mounted || token != _loadToken) return;
      setState(() {
        _snapshot = snapshot;
        _error = null;
        _loading = false;
      });
    } catch (error) {
      if (!mounted || token != _loadToken) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  void _onSearchChanged(String value) {
    final shouldReload =
        widget.module.source == ModuleDataSource.capital &&
        value.trim().isEmpty &&
        _serverSearch.isNotEmpty;
    setState(() {
      _query = value;
      _visibleCount = _pageSize;
      if (value.trim().isEmpty) _serverSearch = '';
    });
    if (shouldReload) _load(showSkeleton: false);
  }

  void _onSearchSubmitted(String value) {
    if (widget.module.source != ModuleDataSource.capital) return;
    final search = value.trim();
    if (search == _serverSearch) return;
    setState(() {
      _query = value;
      _serverSearch = search;
      _visibleCount = _pageSize;
    });
    _load(showSkeleton: false);
  }

  void _clearFilters() {
    final needsReload =
        widget.module.source == ModuleDataSource.capital &&
        _serverSearch.isNotEmpty;
    _searchController.clear();
    setState(() {
      _query = '';
      _serverSearch = '';
      _statusFilter = null;
      _sort = RecordSort.newest;
      _visibleCount = _pageSize;
    });
    if (needsReload) _load(showSkeleton: false);
  }

  @override
  Widget build(BuildContext context) {
    if (_accessDenied) {
      return Scaffold(
        backgroundColor: AppTheme.bgCanvas,
        appBar: MaisAppBar(
          title: '${widget.module.code} ${widget.module.acronym}',
          subtitle: widget.module.name,
        ),
        body: const CoopEmptyState(
          icon: Icons.lock_outline,
          title: 'Access not assigned',
          message:
              'Your role cannot open this module. The backend would also '
              'reject a direct request.',
        ),
      );
    }

    final access = _access;
    return Scaffold(
      backgroundColor: AppTheme.bgCanvas,
      appBar: MaisAppBar(
        title: '${widget.module.code} ${widget.module.acronym}',
        subtitle: widget.module.name,
        actions: [
          PermissionAwareAction(
            allowed: access != null && access.canView(widget.module.code),
            child: IconButton(
              tooltip: 'Refresh ${widget.module.acronym}',
              onPressed: _loading ? null : () => _load(),
              icon: const Icon(Icons.refresh),
            ),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () => _load(showSkeleton: false),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
          children: [
            ModuleHeader(
              module: widget.module,
              accessLabels: access != null && access.isAuthoritative
                  ? access.actionLabelsFor(widget.module.code)
                  : const [],
            ),
            const SizedBox(height: 16),
            ..._buildBody(),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildBody() {
    final degraded = _degradedReason == null
        ? const <Widget>[]
        : <Widget>[
            PermissionDegradedNotice(
              message: _degradedReason!,
              sessionExpired: _sessionExpired,
            ),
            const SizedBox(height: 12),
          ];
    if (_loading) {
      return [
        ...degraded,
        const LoadingSkeleton(
          label: 'Loading records from the cooperative API',
        ),
      ];
    }
    if (_error != null) {
      return [
        ...degraded,
        SizedBox(
          height: 320,
          child: ErrorStateView(
            message: _error.toString(),
            onRetry: () => _load(),
          ),
        ),
      ];
    }

    final snapshot = _snapshot;
    if (snapshot == null) {
      return [
        ...degraded,
        SizedBox(
          height: 260,
          child: ErrorStateView(
            message: 'No module response was returned.',
            onRetry: () => _load(),
          ),
        ),
      ];
    }

    return [
      ...degraded,
      if (!snapshot.isAvailable) ...[
        _UnavailableModuleCard(
          reason: snapshot.unavailableReason!,
          capabilities: widget.module.capabilities,
        ),
      ] else ...[
        if (snapshot.kpis.isNotEmpty) ...[
          const _SectionTitle(title: 'Key indicators'),
          const SizedBox(height: 10),
          _KpiGrid(kpis: snapshot.kpis),
          const SizedBox(height: 18),
        ],
        if (snapshot.dataNote != null) ...[
          _DataNoteCard(
            note: snapshot.dataNote!,
            retrievedAt: snapshot.retrievedAt,
          ),
          const SizedBox(height: 16),
        ],
        if (widget.module.source != ModuleDataSource.dashboard) ...[
          const Text(
            'Search records',
            style: TextStyle(
              fontFamily: AppTheme.fontBody,
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          SearchFilterBar(
            controller: _searchController,
            onChanged: _onSearchChanged,
            onSubmitted: _onSearchSubmitted,
            onFilterTap: _openFilters,
            activeFilterCount: RecordFilterSelection(
              status: _statusFilter,
              sort: _sort,
            ).activeCount,
            hintText: 'Search ${widget.module.acronym} records',
          ),
          const SizedBox(height: 12),
          _buildRecords(snapshot),
        ],
      ],
      const SizedBox(height: 16),
      const Text(
        'All sensitive actions are authorized and recorded by the backend. '
        'The mobile client never posts a financial result on its own.',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: AppTheme.fontBody,
          fontSize: 11,
          height: 1.5,
          color: AppTheme.textTertiary,
        ),
      ),
    ];
  }

  Widget _buildRecords(ModuleSnapshot snapshot) {
    final records = _filteredRecords(snapshot);
    if (records.isEmpty) {
      return SizedBox(
        height: 280,
        child: CoopEmptyState(
          icon: Icons.inbox_outlined,
          title: 'No records found',
          message: snapshot.records.isEmpty
              ? 'This module returned no records for your scope.'
              : 'No records match the current search or filters.',
          actionLabel: snapshot.records.isEmpty ? null : 'Clear filters',
          onAction: snapshot.records.isEmpty ? null : _clearFilters,
        ),
      );
    }

    final visible = records.take(_visibleCount).toList();
    final remaining = records.length - visible.length;
    final nextBatch = remaining < _pageSize ? remaining : _pageSize;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'Showing ${visible.length} of ${records.length} matching records',
                style: const TextStyle(
                  fontFamily: AppTheme.fontBody,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textSecondary,
                ),
              ),
            ),
            if (_statusFilter != null || _sort != RecordSort.newest)
              TextButton.icon(
                onPressed: () {
                  setState(() {
                    _statusFilter = null;
                    _sort = RecordSort.newest;
                    _visibleCount = _pageSize;
                  });
                },
                icon: const Icon(Icons.filter_alt_off_outlined, size: 16),
                label: const Text('Clear'),
              ),
          ],
        ),
        const SizedBox(height: 6),
        for (final record in visible)
          RecordListTile(
            title: record.title,
            subtitle: record.subtitle,
            status: record.status,
            amountLabel: record.amountLabel,
            amount: record.amountDisplay,
            date: record.dateDisplay,
            onTap: () => _openRecord(record),
          ),
        if (remaining > 0)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: () => setState(() {
                  final next = _visibleCount + _pageSize;
                  _visibleCount = next > records.length ? records.length : next;
                }),
                icon: const Icon(Icons.expand_more, size: 18),
                label: Text('Load $nextBatch more'),
              ),
            ),
          ),
      ],
    );
  }

  List<ModuleRecord> _filteredRecords(ModuleSnapshot snapshot) {
    final query = _query.trim().toLowerCase();
    var records = snapshot.records.where((record) {
      if (query.isNotEmpty && !record.searchable.contains(query)) {
        return false;
      }
      if (_statusFilter != null && record.status != _statusFilter) {
        return false;
      }
      return true;
    }).toList();

    records.sort((a, b) {
      switch (_sort) {
        case RecordSort.newest:
          return _compareDate(a.dateValue, b.dateValue, newestFirst: true);
        case RecordSort.oldest:
          return _compareDate(a.dateValue, b.dateValue, newestFirst: false);
        case RecordSort.amountHigh:
          return _compareAmount(
            a.amountValue,
            b.amountValue,
            highestFirst: true,
          );
        case RecordSort.amountLow:
          return _compareAmount(
            a.amountValue,
            b.amountValue,
            highestFirst: false,
          );
        case RecordSort.name:
          return a.title.toLowerCase().compareTo(b.title.toLowerCase());
      }
    });
    return records;
  }

  int _compareDate(DateTime? a, DateTime? b, {required bool newestFirst}) {
    if (a == null && b == null) return 0;
    if (a == null) return 1;
    if (b == null) return -1;
    return newestFirst ? b.compareTo(a) : a.compareTo(b);
  }

  int _compareAmount(double? a, double? b, {required bool highestFirst}) {
    if (a == null && b == null) return 0;
    if (a == null) return 1;
    if (b == null) return -1;
    return highestFirst ? b.compareTo(a) : a.compareTo(b);
  }

  Future<void> _openFilters() async {
    final snapshot = _snapshot;
    if (snapshot == null) return;
    final statuses =
        snapshot.records
            .map((record) => record.status)
            .whereType<String>()
            .where((status) => status.trim().isNotEmpty)
            .toSet()
            .toList()
          ..sort();
    final selection = await showRecordFilterSheet(
      context,
      statuses: statuses,
      current: RecordFilterSelection(status: _statusFilter, sort: _sort),
    );
    if (selection == null || !mounted) return;
    setState(() {
      _statusFilter = selection.status;
      _sort = selection.sort;
      _visibleCount = _pageSize;
    });
  }

  void _openRecord(ModuleRecord record) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) =>
            ModuleRecordDetailScreen(module: widget.module, record: record),
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    return Text(
      title,
      style: const TextStyle(
        fontFamily: AppTheme.fontHeading,
        fontSize: 20,
        fontWeight: FontWeight.w600,
        color: AppTheme.textPrimary,
      ),
    );
  }
}

class _KpiGrid extends StatelessWidget {
  const _KpiGrid({required this.kpis});

  final List<ModuleKpi> kpis;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final useSingleColumn = constraints.maxWidth < 340;
        final cardWidth = useSingleColumn
            ? constraints.maxWidth
            : (constraints.maxWidth - 12) / 2;
        return Wrap(
          spacing: 12,
          runSpacing: 12,
          children: [
            for (final kpi in kpis)
              SizedBox(
                width: cardWidth,
                child: KpiSummaryCard(
                  label: kpi.label,
                  value: kpi.value,
                  detail: kpi.detail,
                ),
              ),
          ],
        );
      },
    );
  }
}

class _DataNoteCard extends StatelessWidget {
  const _DataNoteCard({required this.note, required this.retrievedAt});

  final String note;
  final DateTime? retrievedAt;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppTheme.surfaceSecondary,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(
                Icons.info_outline,
                size: 18,
                color: AppTheme.brandSecondary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  note,
                  style: const TextStyle(
                    fontFamily: AppTheme.fontBody,
                    fontSize: 12,
                    height: 1.5,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          if (retrievedAt != null) ...[
            const SizedBox(height: 8),
            ConnectionStatusIndicator(
              label: 'Retrieved ${formatDateTime(retrievedAt!)}',
            ),
          ],
        ],
      ),
    );
  }
}

class _UnavailableModuleCard extends StatelessWidget {
  const _UnavailableModuleCard({
    required this.reason,
    required this.capabilities,
  });

  final String reason;
  final List<String> capabilities;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppTheme.surfacePrimary,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppTheme.brandPrimaryTint,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.lock_clock_outlined,
                  size: 20,
                  color: AppTheme.brandSecondary,
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Service not yet available',
                  style: TextStyle(
                    fontFamily: AppTheme.fontHeading,
                    fontSize: 17,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            reason,
            style: const TextStyle(
              fontFamily: AppTheme.fontBody,
              fontSize: 13,
              height: 1.55,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 16),
          const Divider(),
          const SizedBox(height: 14),
          const Text(
            'What this module will provide',
            style: TextStyle(
              fontFamily: AppTheme.fontBody,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppTheme.textTertiary,
            ),
          ),
          const SizedBox(height: 8),
          for (final capability in capabilities)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: Icon(
                      Icons.check_circle_outline,
                      size: 16,
                      color: AppTheme.brandSecondary,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      capability,
                      style: const TextStyle(
                        fontFamily: AppTheme.fontBody,
                        fontSize: 13,
                        height: 1.5,
                        color: AppTheme.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 6),
          const Text(
            'No sample balances or placeholder records are shown while the '
            'backend service is unavailable.',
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
