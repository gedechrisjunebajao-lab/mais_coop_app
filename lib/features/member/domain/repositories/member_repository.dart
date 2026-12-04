import '../entities/member_entity.dart';
import '../entities/member_workspace_entities.dart';

abstract interface class MemberRepository {
  Future<MemberEntity> getDashboard();
  Future<List<MemberLoanProduct>> getLoanProducts();
  Future<List<MemberLoanApplication>> getApplications();
  Future<List<MemberRepaymentRecord>> getRepayments();
  Future<MemberEligibilityAssessment> getEligibility();
  Future<MemberLoanApplication> submitApplication({
    required String loanProductId,
    required double requestedAmount,
    required int loanTerm,
    required String loanPurpose,
    Map<String, dynamic> applicationDetails = const {},
    Map<String, dynamic> supportingDocuments = const {},
  });
  Future<Map<String, dynamic>> submitRepayment({
    required String loanId,
    required double amount,
    required String paymentMethod,
    String? idempotencyKey,
  });
  Future<LoanDetail> getLoanDetail(String loanId);
  Future<List<RepaymentInstallment>> getLoanSchedule(String loanId);
  Future<List<MemberSummary>> getMembers({String search = ''});
  Future<Map<String, dynamic>> getMemberDetail(String memberId);
  Future<void> advanceLoanStatus({
    required String loanId,
    required String status,
    String remarks = '',
    double? approvedAmount,
  });
}
