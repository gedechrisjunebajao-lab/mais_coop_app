import 'package:flutter/material.dart';

import '../../../../app/dependency_injection.dart';
import '../../domain/repositories/loan_officer_repository.dart';
import '../../data/loan_application_store.dart';

class LoanOfficerReviewDetailScreen extends StatefulWidget {
  final String appId;

  const LoanOfficerReviewDetailScreen({super.key, required this.appId});

  @override
  State<LoanOfficerReviewDetailScreen> createState() =>
      _LoanOfficerReviewDetailScreenState();
}

class _LoanOfficerReviewDetailScreenState
    extends State<LoanOfficerReviewDetailScreen> {
  final TextEditingController _eligibilityController = TextEditingController();
  final TextEditingController _financialController = TextEditingController();
  final TextEditingController _remarksController = TextEditingController();
  final TextEditingController _missingController = TextEditingController();
  final TextEditingController _assessedAmountController =
      TextEditingController();
  LoanApplicationModel? _app;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadApplication();
  }

  @override
  void dispose() {
    _eligibilityController.dispose();
    _financialController.dispose();
    _remarksController.dispose();
    _missingController.dispose();
    _assessedAmountController.dispose();
    super.dispose();
  }

  Future<void> _loadApplication() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final records = await sl<LoanOfficerRepository>().getApplications();
      Map<String, dynamic>? record;
      for (final item in records) {
        if (item['loanId']?.toString() == widget.appId) {
          record = item;
          break;
        }
      }
      if (record == null) {
        for (final item in loanAppStore.applications) {
          if (item.id == widget.appId) {
            if (!mounted) return;
            setState(() {
              _app = item;
              _populateControllers(item);
              _loading = false;
            });
            return;
          }
        }
        throw Exception('Loan application could not be found.');
      }

      final app = _mapApplication(record);
      if (!mounted) return;
      setState(() {
        _app = app;
        _populateControllers(app);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error.toString();
        _loading = false;
      });
    }
  }

  void _populateControllers(LoanApplicationModel app) {
    _eligibilityController.text = app.assessment.eligibilityAssessment;
    _financialController.text = app.assessment.financialAssessment;
    _remarksController.text = app.assessment.reviewRemarks;
    _missingController.text = app.assessment.missingRequirements;
    _assessedAmountController.text = (app.assessedAmount ?? app.requestedAmount)
        .toStringAsFixed(0);
  }

  LoanApplicationModel _mapApplication(Map<String, dynamic> record) {
    final user = record['userId'];
    final member = user is Map ? Map<String, dynamic>.from(user) : null;
    final memberName = member == null
        ? 'Member'
        : [member['firstName'], member['middleName'], member['lastName']]
              .where((part) => part != null && part.toString().isNotEmpty)
              .join(' ');
    final memberId =
        record['memberId']?.toString() ?? member?['memberId']?.toString() ?? '';
    final product = record['loanProductId'];
    final productName = product is Map
        ? product['name']?.toString() ?? 'Loan'
        : 'Loan';
    final supporting = record['supportingDocuments'];
    final supportingMap = supporting is Map
        ? Map<String, dynamic>.from(supporting)
        : const <String, dynamic>{};
    final details = record['applicationDetails'];
    final detailsMap = details is Map
        ? Map<String, dynamic>.from(details)
        : const <String, dynamic>{};
    final applicationDate = _date(record['applicationDate']);

    return LoanApplicationModel(
      id: record['loanId']?.toString() ?? widget.appId,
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
      submissionDate: applicationDate,
      status: _mapStatus(record['status']?.toString()),
      eligibilityChecks: const [],
      documents: supportingMap.entries
          .map(
            (entry) => DocumentVerificationModel(
              name: entry.key,
              uploadDate: applicationDate,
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
          timestamp: applicationDate,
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
    );
  }

  String _mapStatus(String? status) {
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
        return status ?? 'Pending Review';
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

  void _showSnackbar(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _startReview(LoanApplicationModel app) async {
    try {
      await sl<LoanOfficerRepository>().updateApplicationStatus(
        loanId: app.id,
        status: 'Under Evaluation',
        remarks: 'Application placed under active review.',
      );
      app.status = 'Under Review';
      loanAppStore.addReviewHistory(
        app.id,
        'Jordan Lee (Loan Officer)',
        'Start Review',
        'Application placed under active review.',
      );
      loanAppStore.updateApplication(app);
      _showSnackbar('Application status updated in the database.');
    } catch (error) {
      _showSnackbar(error.toString());
    }
  }

  void _saveAssessment(LoanApplicationModel app) {
    app.assessment.eligibilityAssessment = _eligibilityController.text;
    app.assessment.financialAssessment = _financialController.text;
    app.assessment.reviewRemarks = _remarksController.text;
    app.assessment.missingRequirements = _missingController.text;
    app.assessedAmount =
        double.tryParse(_assessedAmountController.text) ?? app.requestedAmount;
    loanAppStore.addReviewHistory(
      app.id,
      'Jordan Lee (Loan Officer)',
      'Save Assessment',
      'Assessment details updated and saved.',
    );
    loanAppStore.updateApplication(app);
    _showSnackbar('Assessment saved successfully.');
  }

  void _requestAdditionalDocuments(LoanApplicationModel app) {
    app.status = 'Incomplete';
    loanAppStore.addReviewHistory(
      app.id,
      'Jordan Lee (Loan Officer)',
      'Requested Additional Documents',
      _missingController.text,
    );
    loanAppStore.updateApplication(app);
    _showSnackbar('Requested additional documents. Member notified.');
  }

  Future<void> _returnApplication(LoanApplicationModel app) async {
    try {
      await sl<LoanOfficerRepository>().updateApplicationStatus(
        loanId: app.id,
        status: 'Returned for Correction',
        remarks: _remarksController.text,
      );
      app.status = 'Returned';
      loanAppStore.addReviewHistory(
        app.id,
        'Jordan Lee (Loan Officer)',
        'Return Application',
        _remarksController.text,
      );
      loanAppStore.updateApplication(app);
      _showSnackbar('Application return recorded in the database.');
    } catch (error) {
      _showSnackbar(error.toString());
    }
  }

  void _markEligible(LoanApplicationModel app) {
    app.status = 'Eligible';
    loanAppStore.addReviewHistory(
      app.id,
      'Jordan Lee (Loan Officer)',
      'Mark as Eligible',
      'All mandatory criteria verified.',
    );
    loanAppStore.updateApplication(app);
    _showSnackbar('Application marked as Eligible.');
  }

  Future<void> _recommendNextStage(LoanApplicationModel app) async {
    try {
      await sl<LoanOfficerRepository>().updateApplicationStatus(
        loanId: app.id,
        status: 'Endorsed',
        remarks: 'Forwarded to the next processing stage.',
      );
      app.status = 'Recommended';
      app.currentPipelineStep = 1;
      loanAppStore.addReviewHistory(
        app.id,
        'Jordan Lee (Loan Officer)',
        'Recommend for Next Stage',
        'Forwarded to Bookkeeping Officer.',
      );
      loanAppStore.updateApplication(app);
      _showSnackbar('Application forwarded and recorded in the database.');
    } catch (error) {
      _showSnackbar(error.toString());
    }
  }

  void _showHistoryModal(LoanApplicationModel app) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => Container(
        padding: const EdgeInsets.all(20),
        height: MediaQuery.of(context).size.height * 0.6,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Application Review History',
              style: TextStyle(
                fontFamily: 'Outfit',
                fontSize: 18,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            Expanded(
              child: ListView.builder(
                itemCount: app.history.length,
                itemBuilder: (context, index) {
                  final h = app.history[index];
                  return Card(
                    margin: const EdgeInsets.only(bottom: 8),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                h.action,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF2A7C13),
                                ),
                              ),
                              Text(
                                h.timestamp,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: Colors.grey,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'By: ${h.officerName}',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(h.remarks, style: const TextStyle(fontSize: 13)),
                        ],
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

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    if (_error != null || _app == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Loan application')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline, size: 40),
                const SizedBox(height: 12),
                Text(
                  _error ?? 'Loan application could not be loaded.',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: _loadApplication,
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final app = _app!;

    return Scaffold(
      backgroundColor: const Color(0xFFF5F7F4),
      appBar: AppBar(
        title: Text('Review: ${app.id}'),
        actions: [
          IconButton(
            icon: const Icon(Icons.history),
            tooltip: 'View History',
            onPressed: () => _showHistoryModal(app),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Header Card
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFD7DED3)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      app.loanProduct,
                      style: const TextStyle(
                        fontFamily: 'Outfit',
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF8E9),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        app.status,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF2A7C13),
                          fontSize: 12,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  'Applicant: ${app.memberName} (${app.membershipNumber})',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  'Requested Amount: ₱${app.requestedAmount.toStringAsFixed(2)}',
                  style: const TextStyle(fontSize: 14),
                ),
                Text(
                  'Purpose: ${app.loanPurpose}',
                  style: const TextStyle(fontSize: 13, color: Colors.grey),
                ),
                Text(
                  'Repayment Period: ${app.repaymentPeriod}',
                  style: const TextStyle(fontSize: 13, color: Colors.grey),
                ),
                Text(
                  'Submitted Date: ${app.submissionDate}',
                  style: const TextStyle(fontSize: 13, color: Colors.grey),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Eligibility Assessment Section
          const Text(
            '1. Eligibility Assessment',
            style: TextStyle(
              fontFamily: 'Outfit',
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          ...app.eligibilityChecks.map(
            (req) => Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(
                  req.title,
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    fontSize: 14,
                  ),
                ),
                subtitle: Text(
                  req.description,
                  style: const TextStyle(fontSize: 12),
                ),
                trailing: DropdownButton<String>(
                  value: req.status,
                  items:
                      [
                            'Verified',
                            'Pending',
                            'Not Verified',
                            'Requires Attention',
                          ]
                          .map(
                            (s) => DropdownMenuItem(
                              value: s,
                              child: Text(
                                s,
                                style: const TextStyle(fontSize: 12),
                              ),
                            ),
                          )
                          .toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => req.status = val);
                      loanAppStore.updateApplication(app);
                    }
                  },
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Document Verification Section
          const Text(
            '2. Document Verification',
            style: TextStyle(
              fontFamily: 'Outfit',
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          ...app.documents.map(
            (doc) => Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            doc.name,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                        ),
                        Text(
                          doc.uploadDate,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Colors.grey,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<String>(
                            initialValue: doc.status,
                            decoration: const InputDecoration(
                              isDense: true,
                              contentPadding: EdgeInsets.all(8),
                            ),
                            items:
                                [
                                      'Pending Verification',
                                      'Verified',
                                      'Invalid',
                                      'Replacement Requested',
                                    ]
                                    .map(
                                      (s) => DropdownMenuItem(
                                        value: s,
                                        child: Text(
                                          s,
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      ),
                                    )
                                    .toList(),
                            onChanged: (val) {
                              if (val != null) {
                                setState(() => doc.status = val);
                                loanAppStore.updateApplication(app);
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Loan Assessment & Forms
          const Text(
            '3. Loan Assessment & Remarks',
            style: TextStyle(
              fontFamily: 'Outfit',
              fontSize: 16,
              fontWeight: FontWeight.bold,
            ),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _assessedAmountController,
            keyboardType: TextInputType.number,
            decoration: const InputDecoration(
              labelText: 'Assessed / Recommended Loan Amount (₱)',
              filled: true,
              fillColor: Colors.white,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _eligibilityController,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Eligibility Assessment Notes',
              filled: true,
              fillColor: Colors.white,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _financialController,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Financial & Capacity Assessment',
              filled: true,
              fillColor: Colors.white,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _remarksController,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Review Remarks / Return Reason',
              filled: true,
              fillColor: Colors.white,
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _missingController,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Missing / Requested Document Details',
              filled: true,
              fillColor: Colors.white,
            ),
          ),
          const SizedBox(height: 20),

          // Action Buttons
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ElevatedButton.icon(
                onPressed: () => _startReview(app),
                icon: const Icon(Icons.play_arrow),
                label: const Text('Start Review'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF3B82F6),
                  foregroundColor: Colors.white,
                ),
              ),
              ElevatedButton.icon(
                onPressed: () => _saveAssessment(app),
                icon: const Icon(Icons.save),
                label: const Text('Save Assessment'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF10B981),
                  foregroundColor: Colors.white,
                ),
              ),
              ElevatedButton.icon(
                onPressed: () => _requestAdditionalDocuments(app),
                icon: const Icon(Icons.document_scanner),
                label: const Text('Request Docs'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFF59E0B),
                  foregroundColor: Colors.white,
                ),
              ),
              ElevatedButton.icon(
                onPressed: () => _returnApplication(app),
                icon: const Icon(Icons.reply),
                label: const Text('Return App'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFEF4444),
                  foregroundColor: Colors.white,
                ),
              ),
              ElevatedButton.icon(
                onPressed: () => _markEligible(app),
                icon: const Icon(Icons.check_circle),
                label: const Text('Mark Eligible'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF2A7C13),
                  foregroundColor: Colors.white,
                ),
              ),
              ElevatedButton.icon(
                onPressed: () => _recommendNextStage(app),
                icon: const Icon(Icons.forward),
                label: const Text('Recommend (Next Stage)'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF172014),
                  foregroundColor: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 30),
        ],
      ),
    );
  }
}
