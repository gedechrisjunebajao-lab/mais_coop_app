class MemberLoanProduct {
  final String id;
  final String name;
  final double minimumAmount;
  final double maximumAmount;
  final double interestRate;
  final int maximumTermMonths;
  final double shareCapitalMultiplier;
  final List<String> eligibilityRequirements;

  const MemberLoanProduct({
    required this.id,
    required this.name,
    required this.minimumAmount,
    required this.maximumAmount,
    required this.interestRate,
    required this.maximumTermMonths,
    required this.shareCapitalMultiplier,
    required this.eligibilityRequirements,
  });

  factory MemberLoanProduct.fromJson(Map<String, dynamic> json) =>
      MemberLoanProduct(
        id: json['id']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        minimumAmount: _number(json['minimumAmount']),
        maximumAmount: _number(json['maximumAmount']),
        interestRate: _number(json['interestRate']),
        maximumTermMonths: _number(json['maximumTermMonths']).toInt(),
        shareCapitalMultiplier: _number(json['shareCapitalMultiplier']),
        eligibilityRequirements:
            (json['eligibilityRequirements'] as List<dynamic>? ?? const [])
                .map((item) => item.toString())
                .toList(),
      );
}

class MemberLoanApplication {
  final String id;
  final String productName;
  final double requestedAmount;
  final double approvedAmount;
  final double releasedAmount;
  final double interestAmount;
  final double monthlyAmortization;
  final double remainingBalance;
  final int loanTerm;
  final String loanPurpose;
  final DateTime? applicationDate;
  final DateTime? nextDueDate;
  final DateTime? releaseDate;
  final String status;
  final Map<String, dynamic> applicationDetails;
  final Map<String, dynamic> supportingDocuments;

  const MemberLoanApplication({
    required this.id,
    required this.productName,
    required this.requestedAmount,
    required this.approvedAmount,
    this.releasedAmount = 0,
    this.interestAmount = 0,
    this.monthlyAmortization = 0,
    required this.remainingBalance,
    required this.loanTerm,
    required this.loanPurpose,
    required this.applicationDate,
    required this.nextDueDate,
    this.releaseDate,
    required this.status,
    this.applicationDetails = const {},
    this.supportingDocuments = const {},
  });

  factory MemberLoanApplication.fromJson(Map<String, dynamic> json) =>
      MemberLoanApplication(
        id: json['id']?.toString() ?? '',
        productName: json['productName']?.toString() ?? '',
        requestedAmount: _number(json['requestedAmount']),
        approvedAmount: _number(json['approvedAmount']),
        releasedAmount: _number(json['releasedAmount']),
        interestAmount: _optionalNumber(json['interestAmount']) ?? 0,
        monthlyAmortization: _optionalNumber(json['monthlyAmortization']) ?? 0,
        remainingBalance: _number(json['remainingBalance']),
        loanTerm: _number(json['loanTerm']).toInt(),
        loanPurpose: json['loanPurpose']?.toString() ?? '',
        applicationDate: DateTime.tryParse(
          json['applicationDate']?.toString() ?? '',
        ),
        nextDueDate: DateTime.tryParse(json['nextDueDate']?.toString() ?? ''),
        releaseDate: DateTime.tryParse(json['releaseDate']?.toString() ?? ''),
        status: json['status']?.toString() ?? '',
        applicationDetails: _map(json['applicationDetails']),
        supportingDocuments: _map(json['supportingDocuments']),
      );
}

class MemberRepaymentRecord {
  final String id;
  final String type;
  final String loanId;
  final DateTime? date;
  final double principalAmount;
  final double interestAmount;
  final double amount;
  final double? originalLoanAmount;
  final double? loanRemainingBalance;
  final double? totalRepaymentAmount;
  final int? installmentNumber;
  final int? installmentCount;
  final double paidAmount;
  final double? remainingAmount;
  final String status;
  final String referenceNumber;
  final String paymentMethod;

  const MemberRepaymentRecord({
    required this.id,
    required this.type,
    required this.loanId,
    required this.date,
    required this.principalAmount,
    required this.interestAmount,
    required this.amount,
    this.originalLoanAmount,
    this.loanRemainingBalance,
    this.totalRepaymentAmount,
    this.installmentNumber,
    this.installmentCount,
    required this.paidAmount,
    required this.remainingAmount,
    required this.status,
    required this.referenceNumber,
    required this.paymentMethod,
  });

  factory MemberRepaymentRecord.fromJson(Map<String, dynamic> json) =>
      MemberRepaymentRecord(
        id: json['id']?.toString() ?? '',
        type: json['type']?.toString() ?? '',
        loanId: json['loanId']?.toString() ?? '',
        date: DateTime.tryParse(json['date']?.toString() ?? ''),
        principalAmount: _number(json['principalAmount']),
        interestAmount: _number(json['interestAmount']),
        amount: _number(json['amount']),
        originalLoanAmount: _optionalNumber(json['originalLoanAmount']),
        loanRemainingBalance: _optionalNumber(json['loanRemainingBalance']),
        totalRepaymentAmount: _optionalNumber(json['totalRepaymentAmount']),
        installmentNumber: _optionalInt(json['installmentNumber']),
        installmentCount: _optionalInt(json['installmentCount']),
        paidAmount: _number(json['paidAmount']),
        remainingAmount: json['remainingAmount'] == null
            ? null
            : _number(json['remainingAmount']),
        status: json['status']?.toString() ?? '',
        referenceNumber: json['referenceNumber']?.toString() ?? '',
        paymentMethod: json['paymentMethod']?.toString() ?? '',
      );
}

class MemberEligibilityAssessment {
  final String status;
  final bool? eligible;
  final String memberId;
  final String membershipStatus;
  final String accountStatus;
  final double shareCapital;
  final double savingsBalance;
  final double outstandingLoanBalance;
  final List<MemberProductRequirements> productRequirements;
  final String message;

  const MemberEligibilityAssessment({
    required this.status,
    required this.eligible,
    required this.memberId,
    required this.membershipStatus,
    required this.accountStatus,
    required this.shareCapital,
    this.savingsBalance = 0,
    required this.outstandingLoanBalance,
    required this.productRequirements,
    required this.message,
  });

  factory MemberEligibilityAssessment.fromJson(Map<String, dynamic> json) =>
      MemberEligibilityAssessment(
        status: json['status']?.toString() ?? 'Pending',
        eligible: json['eligible'] as bool?,
        memberId: json['memberId']?.toString() ?? '',
        membershipStatus: json['membershipStatus']?.toString() ?? '',
        accountStatus: json['accountStatus']?.toString() ?? '',
        shareCapital: _number(json['shareCapital']),
        savingsBalance: _optionalNumber(json['savingsBalance']) ?? 0,
        outstandingLoanBalance: _number(json['outstandingLoanBalance']),
        productRequirements:
            (json['productRequirements'] as List<dynamic>? ?? const [])
                .map(
                  (item) => MemberProductRequirements.fromJson(
                    item as Map<String, dynamic>,
                  ),
                )
                .toList(),
        message: json['message']?.toString() ?? '',
      );
}

class MemberProductRequirements {
  final String productName;
  final List<String> requirements;

  const MemberProductRequirements({
    required this.productName,
    required this.requirements,
  });

  factory MemberProductRequirements.fromJson(Map<String, dynamic> json) =>
      MemberProductRequirements(
        productName: json['productName']?.toString() ?? '',
        requirements: (json['requirements'] as List<dynamic>? ?? const [])
            .map((item) => item.toString())
            .toList(),
      );
}

double _number(dynamic value) {
  if (value is num) return value.toDouble();
  final parsed = double.tryParse(value?.toString() ?? '');
  if (parsed == null || !parsed.isFinite) {
    throw const FormatException('Expected a numeric member API value.');
  }
  return parsed;
}

double? _optionalNumber(dynamic value) {
  if (value == null) return null;
  if (value is num && value.isFinite) return value.toDouble();
  final parsed = double.tryParse(value.toString());
  if (parsed == null || !parsed.isFinite) {
    throw const FormatException(
      'Expected an optional numeric member API value.',
    );
  }
  return parsed;
}

int? _optionalInt(dynamic value) {
  final parsed = _optionalNumber(value);
  if (parsed == null) return null;
  if (parsed != parsed.truncateToDouble()) {
    throw const FormatException('Expected an integer member API value.');
  }
  return parsed.toInt();
}

Map<String, dynamic> _map(dynamic value) {
  if (value is Map) return Map<String, dynamic>.from(value);
  return const {};
}

class LoanStageEvent {
  final String status;
  final String actorId;
  final String role;
  final DateTime? at;
  final String remarks;

  const LoanStageEvent({
    required this.status,
    required this.actorId,
    required this.role,
    required this.at,
    required this.remarks,
  });

  factory LoanStageEvent.fromJson(Map<String, dynamic> json) => LoanStageEvent(
        status: json['status']?.toString() ?? '',
        actorId: json['actorId']?.toString() ?? '',
        role: json['role']?.toString() ?? '',
        at: DateTime.tryParse(json['at']?.toString() ?? ''),
        remarks: json['remarks']?.toString() ?? '',
      );
}

class LoanAllowedAction {
  final String targetStatus;
  final String actionName;

  const LoanAllowedAction({
    required this.targetStatus,
    required this.actionName,
  });

  factory LoanAllowedAction.fromJson(Map<String, dynamic> json) => LoanAllowedAction(
        targetStatus: json['targetStatus']?.toString() ?? '',
        actionName: json['actionName']?.toString() ?? '',
      );
}

class LoanDetail extends MemberLoanApplication {
  final List<LoanStageEvent> stageHistory;
  final List<LoanAllowedAction> allowedActions;

  const LoanDetail({
    required super.id,
    required super.productName,
    required super.requestedAmount,
    required super.approvedAmount,
    super.releasedAmount,
    super.interestAmount,
    super.monthlyAmortization,
    required super.remainingBalance,
    required super.loanTerm,
    required super.loanPurpose,
    required super.applicationDate,
    required super.nextDueDate,
    super.releaseDate,
    required super.status,
    super.applicationDetails,
    super.supportingDocuments,
    this.stageHistory = const [],
    this.allowedActions = const [],
  });

  factory LoanDetail.fromJson(Map<String, dynamic> json) {
    final app = MemberLoanApplication.fromJson(json);
    return LoanDetail(
      id: app.id,
      productName: app.productName,
      requestedAmount: app.requestedAmount,
      approvedAmount: app.approvedAmount,
      releasedAmount: app.releasedAmount,
      interestAmount: app.interestAmount,
      monthlyAmortization: app.monthlyAmortization,
      remainingBalance: app.remainingBalance,
      loanTerm: app.loanTerm,
      loanPurpose: app.loanPurpose,
      applicationDate: app.applicationDate,
      nextDueDate: app.nextDueDate,
      releaseDate: app.releaseDate,
      status: app.status,
      applicationDetails: app.applicationDetails,
      supportingDocuments: app.supportingDocuments,
      stageHistory: (json['stageHistory'] as List<dynamic>? ?? const [])
          .map((item) => LoanStageEvent.fromJson(_map(item)))
          .toList(),
      allowedActions: (json['allowedActions'] as List<dynamic>? ?? const [])
          .map((item) => LoanAllowedAction.fromJson(_map(item)))
          .toList(),
    );
  }
}

class RepaymentInstallment {
  final String id;
  final int installmentNumber;
  final DateTime? dueDate;
  final double principalAmount;
  final double interestAmount;
  final double totalAmortization;
  final double paidAmount;
  final double remainingAmount;
  final String paymentStatus;

  const RepaymentInstallment({
    required this.id,
    required this.installmentNumber,
    required this.dueDate,
    required this.principalAmount,
    required this.interestAmount,
    required this.totalAmortization,
    required this.paidAmount,
    required this.remainingAmount,
    required this.paymentStatus,
  });

  factory RepaymentInstallment.fromJson(Map<String, dynamic> json) =>
      RepaymentInstallment(
        id: json['id']?.toString() ?? '',
        installmentNumber: _number(json['installmentNumber']).toInt(),
        dueDate: DateTime.tryParse(json['dueDate']?.toString() ?? ''),
        principalAmount: _number(json['principalAmount']),
        interestAmount: _number(json['interestAmount']),
        totalAmortization: _number(json['totalAmortization']),
        paidAmount: _number(json['paidAmount']),
        remainingAmount: _number(json['remainingAmount']),
        paymentStatus: json['paymentStatus']?.toString() ?? '',
      );
}

class MemberSummary {
  final String id;
  final String userId;
  final String memberId;
  final String fullName;
  final String email;
  final String phoneNumber;
  final String membershipStatus;
  final String accountStatus;
  final double shareCapital;
  final double savingsBalance;
  final double outstandingLoanBalance;

  const MemberSummary({
    required this.id,
    required this.userId,
    required this.memberId,
    required this.fullName,
    required this.email,
    required this.phoneNumber,
    required this.membershipStatus,
    required this.accountStatus,
    required this.shareCapital,
    required this.savingsBalance,
    required this.outstandingLoanBalance,
  });

  factory MemberSummary.fromJson(Map<String, dynamic> json) => MemberSummary(
        id: json['id']?.toString() ?? '',
        userId: json['userId']?.toString() ?? '',
        memberId: json['memberId']?.toString() ?? '',
        fullName: json['fullName']?.toString() ?? '',
        email: json['email']?.toString() ?? '',
        phoneNumber: json['phoneNumber']?.toString() ?? '',
        membershipStatus: json['membershipStatus']?.toString() ?? '',
        accountStatus: json['accountStatus']?.toString() ?? '',
        shareCapital: _number(json['shareCapital']),
        savingsBalance: _number(json['savingsBalance']),
        outstandingLoanBalance: _number(json['outstandingLoanBalance']),
      );
}
