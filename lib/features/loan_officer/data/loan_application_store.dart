import 'package:flutter/foundation.dart';

class LoanApplicationModel {
  final String id;
  final String memberId;
  final String memberName;
  final String membershipNumber;
  final String loanProduct;
  final double requestedAmount;
  double? assessedAmount;
  final String loanPurpose;
  final String repaymentPeriod;
  final String submissionDate;
  String status; // 'Pending Review', 'Under Review', 'Eligible', 'Incomplete', 'Returned', 'Recommended', 'Approved', 'Released'
  final List<EligibilityRequirementModel> eligibilityChecks;
  final List<DocumentVerificationModel> documents;
  LoanAssessmentModel assessment;
  final List<ReviewHistoryModel> history;
  int currentPipelineStep; // 0: Loan Officer, 1: Bookkeeping, 2: Accounting, 3: Head Admin, 4: Cashier
  final List<String> pipelineStages;

  LoanApplicationModel({
    required this.id,
    required this.memberId,
    required this.memberName,
    required this.membershipNumber,
    required this.loanProduct,
    required this.requestedAmount,
    this.assessedAmount,
    required this.loanPurpose,
    required this.repaymentPeriod,
    required this.submissionDate,
    required this.status,
    required this.eligibilityChecks,
    required this.documents,
    required this.assessment,
    required this.history,
    required this.currentPipelineStep,
    required this.pipelineStages,
  });

  LoanApplicationModel copyWith({
    String? status,
    double? assessedAmount,
    LoanAssessmentModel? assessment,
    int? currentPipelineStep,
  }) {
    return LoanApplicationModel(
      id: id,
      memberId: memberId,
      memberName: memberName,
      membershipNumber: membershipNumber,
      loanProduct: loanProduct,
      requestedAmount: requestedAmount,
      assessedAmount: assessedAmount ?? this.assessedAmount,
      loanPurpose: loanPurpose,
      repaymentPeriod: repaymentPeriod,
      submissionDate: submissionDate,
      status: status ?? this.status,
      eligibilityChecks: eligibilityChecks,
      documents: documents,
      assessment: assessment ?? this.assessment,
      history: history,
      currentPipelineStep: currentPipelineStep ?? this.currentPipelineStep,
      pipelineStages: pipelineStages,
    );
  }
}

class EligibilityRequirementModel {
  final String title;
  final String description;
  String status; // 'Verified', 'Pending', 'Not Verified', 'Requires Attention'

  EligibilityRequirementModel({
    required this.title,
    required this.description,
    required this.status,
  });
}

class DocumentVerificationModel {
  final String name;
  final String uploadDate;
  String status; // 'Pending Verification', 'Verified', 'Invalid', 'Replacement Requested'
  String? remarks;

  DocumentVerificationModel({
    required this.name,
    required this.uploadDate,
    required this.status,
    this.remarks,
  });
}

class LoanAssessmentModel {
  String eligibilityAssessment;
  String financialAssessment;
  String reviewRemarks;
  String missingRequirements;
  String recommendedAction;

  LoanAssessmentModel({
    required this.eligibilityAssessment,
    required this.financialAssessment,
    required this.reviewRemarks,
    required this.missingRequirements,
    required this.recommendedAction,
  });
}

class ReviewHistoryModel {
  final String timestamp;
  final String officerName;
  final String action;
  final String remarks;

  ReviewHistoryModel({
    required this.timestamp,
    required this.officerName,
    required this.action,
    required this.remarks,
  });
}

class ReceiptModel {
  final String receiptId;
  final String transactionId;
  final String applicationId;
  final String memberName;
  final String memberId;
  final String loanReference;
  final String loanType;
  final double approvedAmount;
  final String releaseDate;
  final String releaseTime;
  final String cashierName;
  String status; // 'Draft', 'Prepared', 'Confirmed', 'Completed'

  ReceiptModel({
    required this.receiptId,
    required this.transactionId,
    required this.applicationId,
    required this.memberName,
    required this.memberId,
    required this.loanReference,
    required this.loanType,
    required this.approvedAmount,
    required this.releaseDate,
    required this.releaseTime,
    required this.cashierName,
    required this.status,
  });
}

class TransactionModel {
  final String transactionId;
  final String receiptId;
  final String memberId;
  final String memberName;
  final String loanReference;
  final double amount;
  final String cashierName;
  final String releaseDate;
  final String releaseTime;
  final String status; // 'Completed'
  final String applicationId;

  TransactionModel({
    required this.transactionId,
    required this.receiptId,
    required this.memberId,
    required this.memberName,
    required this.loanReference,
    required this.amount,
    required this.cashierName,
    required this.releaseDate,
    required this.releaseTime,
    required this.status,
    required this.applicationId,
  });
}

class MemberFinancialRecord {
  final String memberId;
  final String membershipNumber;
  String memberName;
  String membershipStatus;
  double shareCapital;
  double savingsBalance;
  double activeLoanBalance;
  final List<ContributionRecord> contributions;
  final List<RepaymentRecord> repayments;

  MemberFinancialRecord({
    required this.memberId,
    required this.membershipNumber,
    required this.memberName,
    required this.membershipStatus,
    required this.shareCapital,
    required this.savingsBalance,
    required this.activeLoanBalance,
    required this.contributions,
    required this.repayments,
  });

  double get totalEquity => shareCapital + savingsBalance;
}

class ContributionRecord {
  final String id;
  final String memberId;
  final double amount;
  final String date;
  final String reference;
  final String type;

  const ContributionRecord({
    required this.id,
    required this.memberId,
    required this.amount,
    required this.date,
    required this.reference,
    required this.type,
  });
}

class RepaymentRecord {
  final String id;
  final String memberId;
  final String applicationId;
  final double amount;
  final double remainingBalance;
  final String date;
  final String reference;
  final String paymentMethod;
  final String collectedBy;
  String status;

  RepaymentRecord({
    required this.id,
    required this.memberId,
    required this.applicationId,
    required this.amount,
    required this.remainingBalance,
    required this.date,
    required this.reference,
    required this.paymentMethod,
    required this.collectedBy,
    required this.status,
  });
}

class CooperativeLoanProduct {
  final String id;
  final String name;
  final double minimumAmount;
  final double maximumAmount;
  final int maximumTermMonths;
  bool active;

  CooperativeLoanProduct({
    required this.id,
    required this.name,
    required this.minimumAmount,
    required this.maximumAmount,
    required this.maximumTermMonths,
    required this.active,
  });
}

class CooperativeLoanPolicy {
  double minimumShareCapital;
  double minimumSavings;
  int minimumMembershipMonths;
  double loanMultiplier;
  double maximumLoanableAmount;

  CooperativeLoanPolicy({
    required this.minimumShareCapital,
    required this.minimumSavings,
    required this.minimumMembershipMonths,
    required this.loanMultiplier,
    required this.maximumLoanableAmount,
  });
}

class CooperativeFinancialTransaction {
  final String id;
  final String memberId;
  final String memberName;
  final String type;
  final double amount;
  final String paymentMethod;
  final String reference;
  final String date;
  final String cashierName;
  final String description;
  String status;

  CooperativeFinancialTransaction({
    required this.id,
    required this.memberId,
    required this.memberName,
    required this.type,
    required this.amount,
    required this.paymentMethod,
    required this.reference,
    required this.date,
    required this.cashierName,
    required this.description,
    required this.status,
  });
}

class LoanAppointment {
  final String id;
  final String memberId;
  final String memberName;
  final String date;
  final String time;
  final String officerName;
  final String reason;
  String status;

  LoanAppointment({
    required this.id,
    required this.memberId,
    required this.memberName,
    required this.date,
    required this.time,
    required this.officerName,
    required this.reason,
    required this.status,
  });
}

class LedgerEntry {
  final String journalReference;
  final String transactionReference;
  final String accountName;
  final double debit;
  final double credit;
  final String postingDate;
  final String description;
  final String preparedBy;
  final String verificationStatus;

  const LedgerEntry({
    required this.journalReference,
    required this.transactionReference,
    required this.accountName,
    required this.debit,
    required this.credit,
    required this.postingDate,
    required this.description,
    required this.preparedBy,
    required this.verificationStatus,
  });
}

class CooperativeAuditEntry {
  final String id;
  final String userId;
  final String employeeName;
  final String role;
  final String action;
  final String affectedMemberId;
  final String reference;
  final String previousValue;
  final String newValue;
  final String dateTime;
  final String reason;

  const CooperativeAuditEntry({
    required this.id,
    required this.userId,
    required this.employeeName,
    required this.role,
    required this.action,
    required this.affectedMemberId,
    required this.reference,
    required this.previousValue,
    required this.newValue,
    required this.dateTime,
    required this.reason,
  });
}

class NotificationModel {
  final String id;
  final String recipientId; // 'member-001' or 'cashier' or 'all'
  final String title;
  final String message;
  final String timestamp;
  bool isRead;
  final String? applicationId;

  NotificationModel({
    required this.id,
    required this.recipientId,
    required this.title,
    required this.message,
    required this.timestamp,
    this.isRead = false,
    this.applicationId,
  });
}

class LoanApplicationStore extends ChangeNotifier {
  static final LoanApplicationStore _instance =
      LoanApplicationStore._internal();
  factory LoanApplicationStore() => _instance;

  LoanApplicationStore._internal() {
    // Prototype-only records are not initialized. Data is loaded by database-backed APIs.
  }

  final List<LoanApplicationModel> _applications = [];
  final List<ReceiptModel> _receipts = [];
  final List<TransactionModel> _transactions = [];
  final List<NotificationModel> _notifications = [];
  final List<MemberFinancialRecord> _memberRecords = [];
  final List<CooperativeLoanProduct> _loanProducts = [];
  final List<CooperativeFinancialTransaction> _financialTransactions = [];
  final List<LoanAppointment> _appointments = [];
  final List<LedgerEntry> _ledgerEntries = [];
  final List<CooperativeAuditEntry> _auditEntries = [];
  CooperativeLoanPolicy _loanPolicy = CooperativeLoanPolicy(
    minimumShareCapital: 0,
    minimumSavings: 0,
    minimumMembershipMonths: 0,
    loanMultiplier: 1,
    maximumLoanableAmount: 0,
  );

  List<LoanApplicationModel> get applications =>
      List.unmodifiable(_applications);
  List<ReceiptModel> get receipts => List.unmodifiable(_receipts);
  List<TransactionModel> get transactions => List.unmodifiable(_transactions);
  List<NotificationModel> get notifications =>
      List.unmodifiable(_notifications);
  List<MemberFinancialRecord> get memberRecords =>
      List.unmodifiable(_memberRecords);
  List<CooperativeLoanProduct> get loanProducts =>
      List.unmodifiable(_loanProducts);
  List<CooperativeFinancialTransaction> get financialTransactions =>
      List.unmodifiable(_financialTransactions);
  List<LoanAppointment> get appointments => List.unmodifiable(_appointments);
  List<LedgerEntry> get ledgerEntries => List.unmodifiable(_ledgerEntries);
  List<CooperativeAuditEntry> get auditEntries =>
      List.unmodifiable(_auditEntries);
  CooperativeLoanPolicy get loanPolicy => _loanPolicy;

  MemberFinancialRecord? getMemberRecord(String memberId) {
    try {
      return _memberRecords.firstWhere((record) => record.memberId == memberId);
    } catch (_) {
      return null;
    }
  }

  List<RepaymentRecord> getRepaymentsFor(String memberId) {
    final record = getMemberRecord(memberId);
    return record == null ? const [] : List.unmodifiable(record.repayments);
  }

  List<NotificationModel> getNotificationsFor(String recipientId) {
    return _notifications
        .where((n) => n.recipientId == recipientId || n.recipientId == 'all')
        .toList();
  }

  ReceiptModel? getReceiptForApplication(String appId) {
    try {
      return _receipts.firstWhere((r) => r.applicationId == appId);
    } catch (_) {
      return null;
    }
  }

  TransactionModel? getTransactionForApplication(String appId) {
    try {
      return _transactions.firstWhere((t) => t.applicationId == appId);
    } catch (_) {
      return null;
    }
  }

  void addApplication(LoanApplicationModel app) {
    _applications.insert(0, app);
    notifyListeners();
  }

  void updateApplication(LoanApplicationModel updatedApp) {
    final index = _applications.indexWhere((a) => a.id == updatedApp.id);
    if (index != -1) {
      _applications[index] = updatedApp;
      notifyListeners();
    }
  }

  bool isReadyForFinalApproval(LoanApplicationModel app) {
    final normalizedStatus = app.status.toLowerCase();
    if (normalizedStatus == 'declined' ||
        normalizedStatus == 'released' ||
        normalizedStatus == 'approved' ||
        normalizedStatus == 'ready for release') {
      return false;
    }

    final hasLoanReview = app.history.any(
      (entry) =>
          entry.action.toLowerCase().contains('loan') ||
          entry.action.toLowerCase().contains('eligible') ||
          entry.action.toLowerCase().contains('recommend'),
    );
    final hasAccountingVerification = app.history.any(
      (entry) =>
          entry.action.toLowerCase().contains('account') ||
          entry.action.toLowerCase().contains('verify payment'),
    );
    final hasPreAudit = app.history.any(
      (entry) =>
          entry.action.toLowerCase().contains('pre-audit') ||
          entry.action.toLowerCase() == 'complete pre-audit' ||
          entry.action.toLowerCase().contains('forward to head admin'),
    );

    return app.currentPipelineStep >= 3 &&
        (hasLoanReview ||
            normalizedStatus == 'forwarded to admin' ||
            normalizedStatus == 'completed') &&
        (hasAccountingVerification ||
            normalizedStatus == 'forwarded to admin' ||
            normalizedStatus == 'completed') &&
        (hasPreAudit ||
            normalizedStatus == 'forwarded to admin' ||
            normalizedStatus == 'completed');
  }

  bool approveApplication({
    required String appId,
    required double approvedAmount,
    required String remarks,
  }) {
    if (remarks.trim().isEmpty || approvedAmount <= 0) return false;
    final index = _applications.indexWhere((app) => app.id == appId);
    if (index == -1) return false;

    final app = _applications[index];
    if (!isReadyForFinalApproval(app)) return false;

    app.assessedAmount = approvedAmount;
    app.status = 'Approved';
    app.currentPipelineStep = 4;
    app.assessment.reviewRemarks = remarks.trim();
    app.assessment.recommendedAction = 'Ready for Cash Release';
    app.history.insert(
      0,
      ReviewHistoryModel(
        timestamp: _formatDate(DateTime.now()),
        officerName: 'Avery Chen (Head Admin)',
        action: 'Final Approval Granted',
        remarks:
            'Approved amount: ₱${approvedAmount.toStringAsFixed(2)}. $remarks',
      ),
    );

    _notifications.add(
      NotificationModel(
        id: 'NOTIF-${DateTime.now().millisecondsSinceEpoch}',
        recipientId: app.memberId,
        title: 'Loan Approved',
        message:
            'Your loan application ${app.id} was approved for ₱${approvedAmount.toStringAsFixed(2)} and is ready for cashier release.',
        timestamp: _formatDate(DateTime.now()),
        applicationId: app.id,
      ),
    );
    _notifications.add(
      NotificationModel(
        id: 'NOTIF-${DateTime.now().millisecondsSinceEpoch}-cashier',
        recipientId: 'cashier',
        title: 'Approved Loan Ready for Release',
        message: '${app.memberName} (${app.id}) is approved for cash release.',
        timestamp: _formatDate(DateTime.now()),
        applicationId: app.id,
      ),
    );
    notifyListeners();
    return true;
  }

  bool returnApplication({
    required String appId,
    required String reason,
    required String responsibleStage,
  }) {
    if (reason.trim().isEmpty) return false;
    final index = _applications.indexWhere((app) => app.id == appId);
    if (index == -1) return false;

    final app = _applications[index];
    if (app.status == 'Approved' ||
        app.status == 'Ready for Release' ||
        app.status == 'Released' ||
        app.status == 'Declined') {
      return false;
    }

    app.status = 'Returned';
    app.currentPipelineStep = switch (responsibleStage) {
      'Loan Officer' => 0,
      'Bookkeeping Officer' => 1,
      'Account Officer' => 2,
      _ => app.currentPipelineStep,
    };
    app.assessment.reviewRemarks = reason.trim();
    app.history.insert(
      0,
      ReviewHistoryModel(
        timestamp: _formatDate(DateTime.now()),
        officerName: 'Avery Chen (Head Admin)',
        action: 'Returned for Correction',
        remarks: 'Return to $responsibleStage: ${reason.trim()}',
      ),
    );
    _notifications.add(
      NotificationModel(
        id: 'NOTIF-${DateTime.now().millisecondsSinceEpoch}',
        recipientId: app.memberId,
        title: 'Loan Application Returned',
        message:
            'Your application ${app.id} requires correction. Reason: ${reason.trim()}',
        timestamp: _formatDate(DateTime.now()),
        applicationId: app.id,
      ),
    );
    notifyListeners();
    return true;
  }

  bool declineApplication({required String appId, required String reason}) {
    if (reason.trim().isEmpty) return false;
    final index = _applications.indexWhere((app) => app.id == appId);
    if (index == -1) return false;

    final app = _applications[index];
    if (app.status == 'Approved' ||
        app.status == 'Ready for Release' ||
        app.status == 'Released' ||
        app.status == 'Declined') {
      return false;
    }

    app.status = 'Declined';
    app.assessment.reviewRemarks = reason.trim();
    app.history.insert(
      0,
      ReviewHistoryModel(
        timestamp: _formatDate(DateTime.now()),
        officerName: 'Avery Chen (Head Admin)',
        action: 'Application Declined',
        remarks: reason.trim(),
      ),
    );
    _notifications.add(
      NotificationModel(
        id: 'NOTIF-${DateTime.now().millisecondsSinceEpoch}',
        recipientId: app.memberId,
        title: 'Loan Application Declined',
        message:
            'Your application ${app.id} was declined. Reason: ${reason.trim()}',
        timestamp: _formatDate(DateTime.now()),
        applicationId: app.id,
      ),
    );
    notifyListeners();
    return true;
  }

  bool addContribution({
    required String memberId,
    required double amount,
    required String type,
    required String reference,
  }) {
    if (amount <= 0 || reference.trim().isEmpty) return false;
    final record = getMemberRecord(memberId);
    if (record == null) return false;
    if (record.contributions.any(
      (item) => item.reference == reference.trim(),
    )) {
      return false;
    }

    record.contributions.insert(
      0,
      ContributionRecord(
        id: 'CON-${DateTime.now().millisecondsSinceEpoch}',
        memberId: memberId,
        amount: amount,
        date: _formatDate(DateTime.now()),
        reference: reference.trim(),
        type: type,
      ),
    );
    record.shareCapital += type == 'Share capital' ? amount : 0;
    record.savingsBalance += type == 'Share capital' ? 0 : amount;
    notifyListeners();
    return true;
  }

  bool collectRepayment({
    required String memberId,
    required String applicationId,
    required double amount,
    required String paymentMethod,
    required String reference,
    required String collectedBy,
  }) {
    if (amount <= 0 || reference.trim().isEmpty) return false;
    final record = getMemberRecord(memberId);
    if (record == null || record.activeLoanBalance < amount) return false;
    if (record.repayments.any((item) => item.reference == reference.trim())) {
      return false;
    }

    record.repayments.insert(
      0,
      RepaymentRecord(
        id: 'REP-${DateTime.now().millisecondsSinceEpoch}',
        memberId: memberId,
        applicationId: applicationId,
        amount: amount,
        remainingBalance: record.activeLoanBalance - amount,
        date: _formatDate(DateTime.now()),
        reference: reference.trim(),
        paymentMethod: paymentMethod,
        collectedBy: collectedBy,
        status: 'Completed',
      ),
    );
    record.activeLoanBalance -= amount;
    record.savingsBalance += amount;
    _notifications.add(
      NotificationModel(
        id: 'NOTIF-${DateTime.now().millisecondsSinceEpoch}',
        recipientId: memberId,
        title: 'Loan payment received',
        message:
            'Payment of ₱${amount.toStringAsFixed(2)} was recorded. Reference ${reference.trim()}.',
        timestamp: _formatDate(DateTime.now()),
        applicationId: applicationId,
      ),
    );
    notifyListeners();
    return true;
  }

  bool updateMemberAccount({
    required String memberId,
    required String membershipStatus,
  }) {
    final record = getMemberRecord(memberId);
    if (record == null) return false;
    record.membershipStatus = membershipStatus;
    notifyListeners();
    return true;
  }

  bool recordFinancialTransaction({
    required String memberId,
    required String type,
    required double amount,
    required String paymentMethod,
    required String reference,
    required String cashierName,
    required String description,
  }) {
    if (amount <= 0 || reference.trim().isEmpty) return false;
    final record = getMemberRecord(memberId);
    if (record == null) return false;
    if (_financialTransactions.any(
      (transaction) =>
          transaction.reference == reference.trim() &&
          transaction.status != 'Returned' &&
          transaction.status != 'Cancelled',
    )) {
      return false;
    }

    final now = DateTime.now();
    _financialTransactions.insert(
      0,
      CooperativeFinancialTransaction(
        id: 'TXN-${now.millisecondsSinceEpoch}',
        memberId: memberId,
        memberName: record.memberName,
        type: type,
        amount: amount,
        paymentMethod: paymentMethod,
        reference: reference.trim(),
        date: _formatDate(now),
        cashierName: cashierName,
        description: description.trim(),
        status: 'Pending',
      ),
    );
    _addAudit(
      userId: cashierName,
      employeeName: cashierName,
      role: 'Cashier',
      action: 'Created financial transaction',
      affectedMemberId: memberId,
      reference: reference.trim(),
      previousValue: 'No transaction',
      newValue: 'Pending',
      reason: description.trim(),
    );
    notifyListeners();
    return true;
  }

  bool postFinancialTransaction({
    required String transactionId,
    required String postedBy,
  }) {
    final index = _financialTransactions.indexWhere(
      (transaction) => transaction.id == transactionId,
    );
    if (index == -1) return false;
    final transaction = _financialTransactions[index];
    if (transaction.status == 'Posted') return false;
    if (transaction.status == 'Cancelled' || transaction.status == 'Returned') {
      return false;
    }

    final record = getMemberRecord(transaction.memberId);
    if (record == null) return false;
    if (transaction.type == 'Share Capital Contribution') {
      record.shareCapital += transaction.amount;
    } else if (transaction.type == 'Savings Deposit') {
      record.savingsBalance += transaction.amount;
    } else if (transaction.type == 'Loan Repayment') {
      record.activeLoanBalance = (record.activeLoanBalance - transaction.amount)
          .clamp(0, double.infinity);
    } else if (transaction.type == 'Savings Withdrawal') {
      if (record.savingsBalance < transaction.amount) return false;
      record.savingsBalance -= transaction.amount;
    }

    transaction.status = 'Posted';
    final now = DateTime.now();
    final journalReference = 'JV-${now.millisecondsSinceEpoch}';
    _ledgerEntries.insertAll(0, [
      LedgerEntry(
        journalReference: journalReference,
        transactionReference: transaction.id,
        accountName: transaction.type,
        debit: transaction.amount,
        credit: 0,
        postingDate: _formatDate(now),
        description: transaction.description,
        preparedBy: postedBy,
        verificationStatus: 'Verified',
      ),
      LedgerEntry(
        journalReference: journalReference,
        transactionReference: transaction.id,
        accountName: 'Cash / Bank',
        debit: 0,
        credit: transaction.amount,
        postingDate: _formatDate(now),
        description: transaction.description,
        preparedBy: postedBy,
        verificationStatus: 'Verified',
      ),
    ]);
    _addAudit(
      userId: postedBy,
      employeeName: postedBy,
      role: 'Bookkeeping Officer',
      action: 'Posted financial transaction',
      affectedMemberId: transaction.memberId,
      reference: transaction.id,
      previousValue: 'Pending',
      newValue: 'Posted',
      reason: 'Authorized posting and balanced ledger entry.',
    );
    notifyListeners();
    return true;
  }

  bool returnFinancialTransaction({
    required String transactionId,
    required String reason,
  }) {
    final transaction = _financialTransactions
        .cast<CooperativeFinancialTransaction?>()
        .firstWhere((item) => item?.id == transactionId, orElse: () => null);
    if (transaction == null ||
        transaction.status == 'Posted' ||
        transaction.status == 'Returned') {
      return false;
    }
    if (reason.trim().isEmpty) return false;
    transaction.status = 'Returned';
    _addAudit(
      userId: 'Bookkeeping Officer',
      employeeName: 'Morgan Patel',
      role: 'Bookkeeping Officer',
      action: 'Returned financial transaction',
      affectedMemberId: transaction.memberId,
      reference: transaction.id,
      previousValue: 'Pending',
      newValue: 'Returned',
      reason: reason.trim(),
    );
    notifyListeners();
    return true;
  }

  Map<String, dynamic> calculateLoanEligibility(String memberId) {
    final record = getMemberRecord(memberId);
    if (record == null) {
      return {
        'eligible': false,
        'amount': 0.0,
        'requirements': ['Member record not found'],
      };
    }

    final requirements = <String>[];
    if (record.membershipStatus != 'Active') {
      requirements.add('Membership is not active');
    }
    if (record.shareCapital < _loanPolicy.minimumShareCapital) {
      requirements.add(
        'Minimum share capital of ₱${_loanPolicy.minimumShareCapital.toStringAsFixed(2)} is not met',
      );
    }
    if (record.savingsBalance < _loanPolicy.minimumSavings) {
      requirements.add(
        'Minimum savings of ₱${_loanPolicy.minimumSavings.toStringAsFixed(2)} is not met',
      );
    }
    final maximum = record.shareCapital * _loanPolicy.loanMultiplier;
    final policyMaximum = maximum < _loanPolicy.maximumLoanableAmount
        ? maximum
        : _loanPolicy.maximumLoanableAmount;
    final available = (policyMaximum - record.activeLoanBalance).clamp(
      0.0,
      double.infinity,
    );

    return {
      'eligible': requirements.isEmpty && available > 0,
      'amount': available,
      'requirements': requirements,
    };
  }

  bool createLoanAppointment({
    required String memberId,
    required String date,
    required String time,
    required String officerName,
    required String reason,
  }) {
    final record = getMemberRecord(memberId);
    if (record == null) return false;
    final eligibility = calculateLoanEligibility(memberId);
    if (eligibility['eligible'] != true) return false;
    final key = '$memberId|$date|$time';
    if (_appointments.any(
      (appointment) =>
          '${appointment.memberId}|${appointment.date}|${appointment.time}' ==
              key &&
          appointment.status != 'Cancelled',
    )) {
      return false;
    }
    _appointments.insert(
      0,
      LoanAppointment(
        id: 'APT-${DateTime.now().millisecondsSinceEpoch}',
        memberId: memberId,
        memberName: record.memberName,
        date: date,
        time: time,
        officerName: officerName,
        reason: reason.trim(),
        status: 'Pending',
      ),
    );
    notifyListeners();
    return true;
  }

  bool updateAppointmentStatus({
    required String appointmentId,
    required String status,
  }) {
    final appointment = _appointments.cast<LoanAppointment?>().firstWhere(
      (item) => item?.id == appointmentId,
      orElse: () => null,
    );
    if (appointment == null) return false;
    appointment.status = status;
    notifyListeners();
    return true;
  }

  void updateLoanPolicy({
    required double minimumShareCapital,
    required double minimumSavings,
    required int minimumMembershipMonths,
    required double loanMultiplier,
    required double maximumLoanableAmount,
  }) {
    _loanPolicy = CooperativeLoanPolicy(
      minimumShareCapital: minimumShareCapital,
      minimumSavings: minimumSavings,
      minimumMembershipMonths: minimumMembershipMonths,
      loanMultiplier: loanMultiplier,
      maximumLoanableAmount: maximumLoanableAmount,
    );
    _addAudit(
      userId: 'EMP-HA-01',
      employeeName: 'Avery Chen',
      role: 'Head Admin',
      action: 'Updated cooperative loan policy',
      affectedMemberId: 'ALL',
      reference: 'LOAN-POLICY',
      previousValue: 'Configured policy',
      newValue:
          'Minimum share capital $minimumShareCapital; maximum $maximumLoanableAmount',
      reason: 'Authorized policy adjustment',
    );
    notifyListeners();
  }

  void _addAudit({
    required String userId,
    required String employeeName,
    required String role,
    required String action,
    required String affectedMemberId,
    required String reference,
    required String previousValue,
    required String newValue,
    required String reason,
  }) {
    _auditEntries.insert(
      0,
      CooperativeAuditEntry(
        id: 'AUD-${DateTime.now().millisecondsSinceEpoch}',
        userId: userId,
        employeeName: employeeName,
        role: role,
        action: action,
        affectedMemberId: affectedMemberId,
        reference: reference,
        previousValue: previousValue,
        newValue: newValue,
        dateTime: _formatDate(DateTime.now()),
        reason: reason,
      ),
    );
  }

  void prepareReceipt(String appId, String cashierName) {
    final appIndex = _applications.indexWhere((a) => a.id == appId);
    if (appIndex == -1) return;
    final app = _applications[appIndex];

    // Check if receipt already exists
    final existingReceipt = getReceiptForApplication(appId);
    if (existingReceipt != null) {
      existingReceipt.status = 'Prepared';
      notifyListeners();
      return;
    }

    final receiptId =
        'REC-${DateTime.now().millisecondsSinceEpoch.toString().substring(5)}';
    final txId =
        'TXN-${DateTime.now().millisecondsSinceEpoch.toString().substring(5)}';
    final now = DateTime.now();
    final dateStr = '${_monthName(now.month)} ${now.day}, ${now.year}';
    final timeStr =
        '${now.hour > 12 ? now.hour - 12 : (now.hour == 0 ? 12 : now.hour)}:${now.minute.toString().padLeft(2, '0')} ${now.hour >= 12 ? 'PM' : 'AM'}';

    final receipt = ReceiptModel(
      receiptId: receiptId,
      transactionId: txId,
      applicationId: app.id,
      memberName: app.memberName,
      memberId: app.memberId,
      loanReference: app.id,
      loanType: app.loanProduct,
      approvedAmount: app.assessedAmount ?? app.requestedAmount,
      releaseDate: dateStr,
      releaseTime: timeStr,
      cashierName: cashierName,
      status: 'Prepared',
    );

    _receipts.add(receipt);
    notifyListeners();
  }

  void confirmReceipt(String receiptId) {
    final index = _receipts.indexWhere((r) => r.receiptId == receiptId);
    if (index != -1) {
      _receipts[index].status = 'Confirmed';
      notifyListeners();
    }
  }

  bool releaseLoan({
    required String appId,
    required String cashierName,
    required double amount,
  }) {
    final appIndex = _applications.indexWhere((a) => a.id == appId);
    if (appIndex == -1) return false;
    final app = _applications[appIndex];

    // Cashier release requires a final Head Admin approval.
    final releaseStatus = app.status.toLowerCase();
    if (releaseStatus != 'approved' && releaseStatus != 'ready for release') {
      return false;
    }
    if (getTransactionForApplication(appId) != null) return false;

    final approvedAmount = app.assessedAmount ?? app.requestedAmount;
    if (amount <= 0 || amount != approvedAmount) return false;

    final receipt = getReceiptForApplication(appId);
    if (receipt == null || receipt.status != 'Confirmed') return false;

    // Ensure receipt exists and is confirmed/prepared
    final targetReceipt = receipt;
    targetReceipt.status = 'Completed';

    final now = DateTime.now();
    final dateStr = '${_monthName(now.month)} ${now.day}, ${now.year}';
    final timeStr =
        '${now.hour > 12 ? now.hour - 12 : (now.hour == 0 ? 12 : now.hour)}:${now.minute.toString().padLeft(2, '0')} ${now.hour >= 12 ? 'PM' : 'AM'}';

    // Create transaction record
    final transaction = TransactionModel(
      transactionId: targetReceipt.transactionId,
      receiptId: targetReceipt.receiptId,
      memberId: app.memberId,
      memberName: app.memberName,
      loanReference: app.id,
      amount: amount,
      cashierName: cashierName,
      releaseDate: dateStr,
      releaseTime: timeStr,
      status: 'Completed',
      applicationId: app.id,
    );

    _transactions.add(transaction);

    // Update loan status to Released
    _applications[appIndex] = app.copyWith(
      status: 'Released',
      currentPipelineStep: 4,
    );

    // Add review history
    _applications[appIndex].history.insert(
      0,
      ReviewHistoryModel(
        timestamp: '$dateStr $timeStr',
        officerName: cashierName,
        action: 'Cash Disbursed & Released',
        remarks:
            'Official cash release completed. Receipt #${targetReceipt.receiptId} generated.',
      ),
    );

    final memberRecord = getMemberRecord(app.memberId);
    if (memberRecord != null) {
      memberRecord.activeLoanBalance += amount;
    }

    // Create member notification
    _notifications.add(
      NotificationModel(
        id: 'NOTIF-${DateTime.now().millisecondsSinceEpoch}',
        recipientId: app.memberId,
        title: 'Loan Disbursed & Released!',
        message:
            'Your loan (${app.id}) of ₱${amount.toStringAsFixed(2)} has been successfully released by cashier $cashierName. Receipt #${targetReceipt.receiptId} is now available.',
        timestamp: '$dateStr $timeStr',
        applicationId: app.id,
      ),
    );

    notifyListeners();
    return true;
  }

  void markNotificationAsRead(String notifId) {
    final index = _notifications.indexWhere((n) => n.id == notifId);
    if (index != -1) {
      _notifications[index].isRead = true;
      notifyListeners();
    }
  }

  void markAllNotificationsAsRead([String? recipientId]) {
    for (final notification in _notifications) {
      if (recipientId == null ||
          notification.recipientId == recipientId ||
          notification.recipientId == 'all') {
        notification.isRead = true;
      }
    }
    notifyListeners();
  }

  void addReviewHistory(
    String appId,
    String officerName,
    String action,
    String remarks,
  ) {
    final index = _applications.indexWhere((a) => a.id == appId);
    if (index != -1) {
      final app = _applications[index];
      app.history.insert(
        0,
        ReviewHistoryModel(
          timestamp: _formatDate(DateTime.now()),
          officerName: officerName,
          action: action,
          remarks: remarks,
        ),
      );
      notifyListeners();
    }
  }

  String _formatDate(DateTime dt) {
    return '${_monthName(dt.month)} ${dt.day}, ${dt.year} ${dt.hour > 12 ? dt.hour - 12 : (dt.hour == 0 ? 12 : dt.hour)}:${dt.minute.toString().padLeft(2, '0')} ${dt.hour >= 12 ? 'PM' : 'AM'}';
  }

  String _monthName(int m) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return months[m - 1];
  }
}

final loanAppStore = LoanApplicationStore();
