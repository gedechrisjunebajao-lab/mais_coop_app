import 'package:flutter/material.dart';

import '../../../../app/dependency_injection.dart';
import '../../domain/repositories/loan_officer_repository.dart';
import '../../data/loan_application_store.dart';
import 'loan_officer_review_detail_screen.dart';

class LoanOfficerRequestScreen extends StatefulWidget {
  const LoanOfficerRequestScreen({super.key});

  @override
  State<LoanOfficerRequestScreen> createState() =>
      _LoanOfficerRequestScreenState();
}

class _LoanOfficerRequestScreenState extends State<LoanOfficerRequestScreen> {
  String _searchQuery = '';
  String _selectedFilter = 'All';

  final List<String> _filters = [
    'All',
    'Pending Review',
    'Under Review',
    'Eligible',
    'Incomplete',
    'Returned',
    'Recommended',
  ];

  @override
  void initState() {
    super.initState();
    loanAppStore.addListener(_onStoreChanged);
    _syncBackendApplications();
  }

  Future<void> _syncBackendApplications() async {
    try {
      final records = await sl<LoanOfficerRepository>().getApplications();
      for (final record in records) {
        final id = record['loanId']?.toString() ?? '';
        if (id.isEmpty) continue;
        final existing = loanAppStore.applications.where((app) => app.id == id);
        if (existing.isNotEmpty) continue;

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
        final status = _mapStatus(record['status']?.toString());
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
            assessedAmount: _number(record['approvedAmount']),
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
                remarks: 'Persisted loan application received from Member.',
              ),
            ],
            currentPipelineStep: 0,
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
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error.toString())));
    }
  }

  String _mapStatus(String? status) {
    if (status == null) return 'Pending Review';
    switch (status) {
      case 'Submitted':
        return 'Pending Review';
      case 'Under Evaluation':
        return 'Under Review';
      case 'Returned for Correction':
        return 'Returned';
      case 'Endorsed':
      case 'For Verification':
        return 'Recommended';
      case 'Approved':
      case 'For Release':
        return 'Approved';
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
    if (mounted) setState(() {});
  }

  List<LoanApplicationModel> get _filteredApplications {
    return loanAppStore.applications.where((app) {
      final matchesSearch =
          _searchQuery.isEmpty ||
          app.memberName.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          app.id.toLowerCase().contains(_searchQuery.toLowerCase()) ||
          app.membershipNumber.toLowerCase().contains(
            _searchQuery.toLowerCase(),
          ) ||
          app.loanProduct.toLowerCase().contains(_searchQuery.toLowerCase());

      final matchesFilter =
          _selectedFilter == 'All' ||
          app.status.toLowerCase() == _selectedFilter.toLowerCase();

      return matchesSearch && matchesFilter;
    }).toList();
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'pending review':
        return const Color(0xFFF59E0B);
      case 'under review':
        return const Color(0xFF3B82F6);
      case 'eligible':
      case 'recommended':
        return const Color(0xFF10B981);
      case 'incomplete':
      case 'returned':
        return const Color(0xFFEF4444);
      default:
        return const Color(0xFF6B7280);
    }
  }

  @override
  Widget build(BuildContext context) {
    final apps = _filteredApplications;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Loan Application Intake & Queue',
                    style: TextStyle(
                      fontFamily: 'Outfit',
                      fontSize: 22,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF172014),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh from database',
                  onPressed: _syncBackendApplications,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            ),
            const SizedBox(height: 4),
            const Text(
              'Review member loan requests, check eligibility, verify documents, and record assessments.',
              style: TextStyle(
                fontFamily: 'Open Sans',
                fontSize: 13,
                color: Color(0xFF4C5549),
              ),
            ),
            const SizedBox(height: 16),
            if (loanAppStore.appointments.isNotEmpty) ...[
              const Text(
                'Loan Appointments',
                style: TextStyle(
                  fontFamily: 'Outfit',
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              for (final appointment in loanAppStore.appointments)
                Card(
                  child: ListTile(
                    title: Text(appointment.memberName),
                    subtitle: Text(
                      '${appointment.date} ${appointment.time}\n'
                      '${appointment.reason}\nStatus: ${appointment.status}',
                    ),
                    isThreeLine: true,
                    trailing: PopupMenuButton<String>(
                      onSelected: (_) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Appointment status changes are not available from the server yet.',
                            ),
                          ),
                        );
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(
                          value: 'Confirmed',
                          child: Text('Confirm'),
                        ),
                        PopupMenuItem(
                          value: 'Under Evaluation',
                          child: Text('Start Evaluation'),
                        ),
                        PopupMenuItem(
                          value: 'Completed',
                          child: Text('Complete'),
                        ),
                        PopupMenuItem(
                          value: 'Cancelled',
                          child: Text('Cancel'),
                        ),
                      ],
                    ),
                  ),
                ),
              const SizedBox(height: 12),
            ],
            // Search Bar
            TextField(
              onChanged: (val) => setState(() => _searchQuery = val),
              decoration: InputDecoration(
                hintText: 'Search by member name, ref, or loan product...',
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
            // Filter Chips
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
                      selectedColor: const Color(0xFF172014),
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
            // Applications List
            Expanded(
              child: apps.isEmpty
                  ? Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: const [
                          Icon(
                            Icons.inbox_outlined,
                            size: 48,
                            color: Color(0xFF70796D),
                          ),
                          SizedBox(height: 12),
                          Text(
                            'No applications found',
                            style: TextStyle(
                              fontFamily: 'Outfit',
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF172014),
                            ),
                          ),
                        ],
                      ),
                    )
                  : ListView.builder(
                      itemCount: apps.length,
                      itemBuilder: (context, index) {
                        final app = apps[index];
                        return Card(
                          margin: const EdgeInsets.only(bottom: 12),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                            side: const BorderSide(color: Color(0xFFD7DED3)),
                          ),
                          elevation: 0,
                          child: InkWell(
                            borderRadius: BorderRadius.circular(16),
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => LoanOfficerReviewDetailScreen(
                                    appId: app.id,
                                  ),
                                ),
                              );
                            },
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        app.id,
                                        style: const TextStyle(
                                          fontFamily: 'Open Sans',
                                          fontSize: 12,
                                          fontWeight: FontWeight.bold,
                                          color: Color(0xFF70796D),
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: _getStatusColor(app.status)
                                              .withValues(alpha: 0.15),
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                        child: Text(
                                          app.status,
                                          style: TextStyle(
                                            fontFamily: 'Open Sans',
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                            color: _getStatusColor(app.status),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 8),
                                  Text(
                                    app.memberName,
                                    style: const TextStyle(
                                      fontFamily: 'Outfit',
                                      fontSize: 16,
                                      fontWeight: FontWeight.bold,
                                      color: Color(0xFF172014),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '${app.loanProduct} • ₱${app.requestedAmount.toStringAsFixed(0)}',
                                    style: const TextStyle(
                                      fontFamily: 'Open Sans',
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF2A7C13),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        'Submitted: ${app.submissionDate}',
                                        style: const TextStyle(
                                          fontFamily: 'Open Sans',
                                          fontSize: 12,
                                          color: Color(0xFF70796D),
                                        ),
                                      ),
                                      const Row(
                                        children: [
                                          Text(
                                            'Review Details',
                                            style: TextStyle(
                                              fontFamily: 'Open Sans',
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                              color: Color(0xFF2A7C13),
                                            ),
                                          ),
                                          SizedBox(width: 4),
                                          Icon(
                                            Icons.arrow_forward_ios,
                                            size: 12,
                                            color: Color(0xFF2A7C13),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
