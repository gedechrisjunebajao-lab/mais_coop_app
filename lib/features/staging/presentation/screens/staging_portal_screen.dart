import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mais_coop_app/app/dependency_injection.dart';
import 'package:mais_coop_app/features/staging/data/repositories/staging_portal_repository.dart';

class StagingPortalScreen extends StatefulWidget {
  const StagingPortalScreen({super.key});

  @override
  State<StagingPortalScreen> createState() => _StagingPortalScreenState();
}

class _StagingPortalScreenState extends State<StagingPortalScreen> {
  final _searchController = TextEditingController();
  String _selectedRole = 'all';
  final int _currentPage = 1;
  final int _limit = 20;

  late Future<StagingAccountsResult> _accountsFuture;

  @override
  void initState() {
    super.initState();
    _loadAccounts();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  void _loadAccounts() {
    final repository = sl<StagingPortalRepository>();
    setState(() {
      _accountsFuture = repository.getStagingAccounts(
        search: _searchController.text.trim(),
        role: _selectedRole,
        page: _currentPage,
        limit: _limit,
      );
    });
  }

  Future<void> _accessAccount(String identifier) async {
    try {
      final repository = sl<StagingPortalRepository>();
      final destination = await repository.accessStagingRole(identifier);
      if (!mounted) return;
      if (destination != null) {
        context.go(destination);
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(error.toString().replaceFirst('Exception: ', '')),
          backgroundColor: Theme.of(context).colorScheme.error,
        ),
      );
    }
  }

  String _formatRoleName(String role) {
    switch (role) {
      case 'member':
        return 'Member';
      case 'loanOfficer':
        return 'Loan Officer';
      case 'accountingOfficer':
        return 'Accounting Officer';
      case 'bookkeepingOfficer':
        return 'Bookkeeping Officer';
      case 'cashier':
        return 'Cashier';
      case 'headAdmin':
        return 'Admin';
      default:
        return role;
    }
  }

  Color _roleColor(String role, ColorScheme colors) {
    switch (role) {
      case 'headAdmin':
        return Colors.purple;
      case 'loanOfficer':
        return colors.primary;
      case 'accountingOfficer':
      case 'bookkeepingOfficer':
        return Colors.teal;
      case 'cashier':
        return Colors.orange;
      case 'member':
      default:
        return Colors.blueGrey;
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Portal Access'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Back',
          onPressed: () {
            if (context.canPop()) {
              context.pop();
            } else {
              context.go('/login');
            }
          },
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh Accounts',
            onPressed: _loadAccounts,
          ),
        ],
      ),
      body: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            color: colors.surfaceContainerHighest.withValues(alpha: 0.5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: 'Search by name, ID, or email...',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _searchController.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchController.clear();
                              _loadAccounts();
                            },
                          )
                        : null,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    filled: true,
                    fillColor: colors.surface,
                  ),
                  onSubmitted: (_) => _loadAccounts(),
                ),
                const SizedBox(height: 12),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      'all',
                      'member',
                      'loanOfficer',
                      'accountingOfficer',
                      'bookkeepingOfficer',
                      'cashier',
                      'headAdmin',
                    ].map((role) {
                      final isSelected = _selectedRole == role;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(role == 'all' ? 'All Roles' : _formatRoleName(role)),
                          selected: isSelected,
                          onSelected: (selected) {
                            if (selected) {
                              setState(() {
                                _selectedRole = role;
                              });
                              _loadAccounts();
                            }
                          },
                        ),
                      );
                    }).toList(),
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: FutureBuilder<StagingAccountsResult>(
              future: _accountsFuture,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting) {
                  return const Center(child: CircularProgressIndicator());
                }
                if (snapshot.hasError) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.error_outline, size: 48, color: colors.error),
                          const SizedBox(height: 16),
                          Text(
                            'Failed to load staging accounts.',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            snapshot.error.toString().replaceFirst('Exception: ', ''),
                            textAlign: TextAlign.center,
                            style: TextStyle(color: colors.outline),
                          ),
                          const SizedBox(height: 16),
                          FilledButton.icon(
                            onPressed: _loadAccounts,
                            icon: const Icon(Icons.refresh),
                            label: const Text('Retry'),
                          ),
                        ],
                      ),
                    ),
                  );
                }

                final result = snapshot.data;
                final records = result?.records ?? [];

                if (records.isEmpty) {
                  return Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.folder_open, size: 64, color: colors.outline),
                        const SizedBox(height: 16),
                        Text(
                          'No database accounts found.',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Run database seeding on the backend (npm run seed) to populate test records.',
                          style: TextStyle(color: colors.outline),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: records.length,
                  itemBuilder: (context, index) {
                    final account = records[index];
                    final roleColor = _roleColor(account.role, colors);

                    return Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      elevation: 2,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    account.name.isNotEmpty ? account.name : 'Unnamed Account',
                                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                          fontWeight: FontWeight.bold,
                                          color: colors.onSurface,
                                        ),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: roleColor.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    _formatRoleName(account.role),
                                    style: TextStyle(
                                      color: roleColor,
                                      fontWeight: FontWeight.bold,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'ID: ${account.id} ${account.memberId.isNotEmpty ? '• Member ID: ${account.memberId}' : ''}',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: colors.outline,
                                  ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Email: ${account.email}',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                            ),
                            if (account.role == 'member') ...[
                              const SizedBox(height: 8),
                              Row(
                                children: [
                                  Text(
                                    'Share Capital: ₱${account.shareCapital.toStringAsFixed(2)}',
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                                  const SizedBox(width: 16),
                                  Text(
                                    'Savings: ₱${account.savingsBalance.toStringAsFixed(2)}',
                                    style: Theme.of(context).textTheme.bodySmall,
                                  ),
                                ],
                              ),
                            ],
                            const SizedBox(height: 12),
                            Wrap(
                              alignment: WrapAlignment.spaceBetween,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                Chip(
                                  label: Text(
                                    account.accountStatus,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: account.accountStatus == 'Active'
                                          ? Colors.green
                                          : Colors.red,
                                    ),
                                  ),
                                  backgroundColor: account.accountStatus == 'Active'
                                      ? Colors.green.withValues(alpha: 0.1)
                                      : Colors.red.withValues(alpha: 0.1),
                                  visualDensity: VisualDensity.compact,
                                ),
                                FilledButton.icon(
                                  onPressed: () => _accessAccount(account.email),
                                  icon: const Icon(Icons.login, size: 16),
                                  label: const Text('Access Workspace'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
