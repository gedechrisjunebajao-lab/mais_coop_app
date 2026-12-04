import 'package:flutter/material.dart';

import '../../../../app/dependency_injection.dart';
import '../../domain/repositories/cashier_repository.dart';
import '../../../loan_officer/data/loan_application_store.dart';
import 'cashier_loan_detail_screen.dart';

class CashierLoanReleasesScreen extends StatefulWidget {
  final Function(String appId)? onOpenDetail;

  const CashierLoanReleasesScreen({super.key, this.onOpenDetail});

  @override
  State<CashierLoanReleasesScreen> createState() =>
      _CashierLoanReleasesScreenState();
}

class _CashierLoanReleasesScreenState extends State<CashierLoanReleasesScreen> {
  String _searchQuery = '';
  String _selectedFilter = 'Ready for Release';

  final List<String> _filters = [
    'All',
    'Ready for Release',
    'Released',
    'Under Review',
  ];

  @override
  void initState() {
    super.initState();
    loanAppStore.addListener(_onStoreChanged);
    _syncBackendApplications();
  }

  Future<void> _syncBackendApplications() async {
    try {
      final records = await sl<CashierRepository>().getApplications();
      for (final record in records) {
        final id = record['loanId']?.toString() ?? '';
        if (id.isEmpty) continue;
        final existing = loanAppStore.applications.where((app) => app.id == id);
        final status = _mapStatus(record['status']?.toString());
        final approvedAmount = _number(record['approvedAmount']);
        if (existing.isNotEmpty) {
          final application = existing.first;
          loanAppStore.updateApplication(
            application.copyWith(
              status: status,
              assessedAmount: approvedAmount > 0
                  ? approvedAmount
                  : application.assessedAmount,
              currentPipelineStep:
                  status == 'Ready for Release' || status == 'Released'
                  ? 4
                  : application.currentPipelineStep,
            ),
          );
          continue;
        }

        final user = record['userId'];
        final member = user is Map ? Map<String, dynamic>.from(user) : null;
        final memberName = member == null
            ? 'Member'
            : [member['firstName'], member['middleName'], member['lastName']]
                  .where((part) => part != null && part.toString().isNotEmpty)
                  .join(' ');
        final memberId =
            record['memberId']?.toString() ??
            member?['memberId']?.toString() ??
            '';
        final product = record['loanProductId'];
        final productName = product is Map
            ? product['name']?.toString() ?? 'Loan'
            : 'Loan';
        final details = record['applicationDetails'];
        final supporting = record['supportingDocuments'];
        final detailsMap = details is Map
            ? Map<String, dynamic>.from(details)
            : const {};
        final supportingMap = supporting is Map
            ? Map<String, dynamic>.from(supporting)
            : const {};

        loanAppStore.addApplication(
          LoanApplicationModel(
            id: id,
            memberId: memberId,
            memberName: memberName,
            membershipNumber: memberId,
            loanProduct: productName,
            requestedAmount: _number(record['requestedAmount']),
            assessedAmount: approvedAmount > 0 ? approvedAmount : null,
            loanPurpose:
                record['loanPurpose']?.toString() ??
                detailsMap['loanPurpose']?.toString() ??
                '',
            repaymentPeriod: '${record['loanTerm'] ?? 0} months',
            submissionDate: _date(record['applicationDate']),
            status: status,
            eligibilityChecks: const [],
            documents: supportingMap.entries
                .map(
                  (entry) => DocumentVerificationModel(
                    name: entry.key,
                    uploadDate: _date(record['applicationDate']),
                    status: entry.value.toString().isEmpty
                        ? 'Pending Verification'
                        : 'Verified',
                    remarks: entry.value.toString(),
                  ),
                )
                .toList(),
            assessment: LoanAssessmentModel(
              eligibilityAssessment: '',
              financialAssessment: '',
              reviewRemarks: record['returnReason']?.toString() ?? '',
              missingRequirements: '',
              recommendedAction: '',
            ),
            history: [
              ReviewHistoryModel(
                timestamp: _date(record['applicationDate']),
                officerName: 'System',
                action: 'Application submitted',
                remarks: 'Persisted loan application received from backend.',
              ),
            ],
            currentPipelineStep: 4,
            pipelineStages: const [
              'Loan Officer',
              'Bookkeeping',
              'Accounting',
              'Head Admin',
              'Cashier',
            ],
          ),
        );
      }
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Failed to load applications: $error')),
      );
    }
  }

  String _mapStatus(String? status) {
    if (status == null) return 'Pending Review';
    switch (status) {
      case 'Approved':
      case 'For Release':
        return 'Ready for Release';
      case 'Active':
        return 'Released';
      default:
        return status;
    }
  }

  double _number(dynamic value) {
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  String _date(dynamic value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    if (date == null) return 'Unknown';
    return '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
  }

  @override
  void dispose() {
    loanAppStore.removeListener(_onStoreChanged);
    super.dispose();
  }

  void _onStoreChanged() {
    if (mounted) setState(() => {});
  }

  List<LoanApplicationModel> get _filteredLoans {
    return loanAppStore.applications.where((app) {
      final matchesSearch =
          _searchQuery.isEmpty ||
          app.memberName.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          app.id.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          app.loanProduct.toLowerCase().contains(_searchQuery.toLowerCase());

      final status = app.status;
      bool matchesFilter = true;
      if (_selectedFilter == 'Ready for Release') {
        matchesFilter = status == 'Approved' || status == 'Ready for Release';
      } else if (_selectedFilter == 'Released') {
        matchesFilter = status == 'Released';
      } else if (_selectedFilter == 'Under Review') {
        matchesFilter = status == 'Under Review' || status == 'Pending Review';
      } else if (_selectedFilter == 'All') {
        matchesFilter =
            status == 'Approved' ||
            status == 'Ready for Release' ||
            status == 'Released' ||
            status == 'Under Review' ||
            status == 'Pending Review';
      }

      return matchesSearch && matchesFilter;
    }).toList();
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'approved':
      case 'ready for release':
        return const Color(0xFFF59E0B);
      case 'released':
      case 'completed':
        return const Color(0xFF10B981);
      default:
        return const Color(0xFF6B7280);
    }
  }

  @override
  Widget build(BuildContext context) {
    final loans = _filteredLoans;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Loan Release & Cash Disbursement',
              style: TextStyle(
                fontFamily: 'Outfit',
                fontSize: 22,
                fontWeight: FontWeight.bold,
                color: Color(0xFF172014),
              ),
            ),
            const SizedBox(height: 4),
            const Text(
              'Inspect Head Admin approved loans, verify member details, prepare receipts, and process cash releases.',
              style: TextStyle(
                fontFamily: 'Open Sans',
                fontSize: 13,
                color: Color(0xFF4C5549),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              onChanged: (val) => setState(() => _searchQuery = val),
              decoration: InputDecoration(
                hintText:
                    'Search by member name, application ID, or loan product...',
                prefixIcon: const Icon(Icons.search, color: Color(0xFF70796D)),
                suffixIcon: _searchQuery.isNotEmpty
                    ? IconButton(
                        icon: const Icon(Icons.clear),
                        onPressed: () => setState(() => _searchQuery = ''),
                      )
                    : null,
                filled: true,
                fillColor: const Color(0xFFEEF1EC),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  vertical: 0,
                  horizontal: 16,
                ),
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: _filters.map((filter) {
                  final isSelected = _selectedFilter == filter;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(filter),
                      selected: isSelected,
                      onSelected: (_) =>
                          setState(() => _selectedFilter = filter),
                      selectedColor: const Color(0xFF007A5E),
                      labelStyle: TextStyle(
                        fontFamily: 'Open Sans',
                        fontSize: 12,
                        color: isSelected
                            ? Colors.white
                            : const Color(0xFF172014),
                        fontWeight: isSelected
                            ? FontWeight.bold
                            : FontWeight.normal,
                      ),
                    ),
                  );
                }).toList(),
              ),
            ),
            const SizedBox(height: 16),
            Expanded(
              child: RefreshIndicator(
                onRefresh: _syncBackendApplications,
                child: loans.isEmpty
                    ? ListView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        children: const [
                          SizedBox(
                            height: 320,
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.folder_open,
                                  size: 56,
                                  color: Color(0xFF9CA3AF),
                                ),
                                SizedBox(height: 12),
                                Text(
                                  'No loans found matching filter.',
                                  style: TextStyle(
                                    fontSize: 15,
                                    color: Color(0xFF4B5563),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      )
                    : ListView.builder(
                        physics: const AlwaysScrollableScrollPhysics(),
                        itemCount: loans.length,
                        itemBuilder: (context, index) {
                          final loan = loans[index];
                          final isApproved =
                              loan.status == 'Approved' ||
                              loan.status == 'Ready for Release';
                          final amount =
                              loan.assessedAmount ?? loan.requestedAmount;

                          return Container(
                            margin: const EdgeInsets.only(bottom: 12),
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: const Color(0xFFE2E8F0),
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.02),
                                  blurRadius: 6,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Text(
                                      loan.id,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.bold,
                                        fontSize: 14,
                                        color: Color(0xFF172014),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: _getStatusColor(loan.status)
                                            .withValues(alpha: 0.12),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Text(
                                        loan.status,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          color: _getStatusColor(loan.status),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                Text(
                                  loan.memberName,
                                  style: const TextStyle(
                                    fontSize: 16,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF111827),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${loan.loanProduct} • ₱${amount.toStringAsFixed(2)}',
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF007A5E),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Submitted: ${loan.submissionDate}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: Color(0xFF6B7280),
                                  ),
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    OutlinedButton.icon(
                                      onPressed: () {
                                        Navigator.push(
                                          context,
                                          MaterialPageRoute(
                                            builder: (_) =>
                                                CashierLoanDetailScreen(
                                                  appId: loan.id,
                                                ),
                                          ),
                                        );
                                      },
                                      icon: const Icon(
                                        Icons.visibility_outlined,
                                        size: 16,
                                      ),
                                      label: Text(
                                        isApproved
                                            ? 'Verify & Release'
                                            : 'View Details',
                                      ),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: const Color(
                                          0xFF007A5E,
                                        ),
                                        side: const BorderSide(
                                          color: Color(0xFF007A5E),
                                        ),
                                        shape: RoundedRectangleBorder(
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
