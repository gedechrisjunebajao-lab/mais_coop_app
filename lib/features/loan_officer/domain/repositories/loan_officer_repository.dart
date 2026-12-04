import '../entities/loan_officer_dashboard_entity.dart';

abstract interface class LoanOfficerRepository {
  Future<LoanOfficerDashboardEntity> getDashboard();
  Future<List<Map<String, dynamic>>> getApplications();
  Future<void> updateApplicationStatus({
    required String loanId,
    required String status,
    String remarks = '',
  });
}
