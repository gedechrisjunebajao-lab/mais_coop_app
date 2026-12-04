import '../entities/accounting_dashboard_entity.dart';

abstract interface class AccountingRepository {
  Future<AccountingDashboardEntity> getDashboard();
  Future<List<Map<String, dynamic>>> getApplications();
  Future<void> updateApplicationStatus({
    required String loanId,
    required String status,
    String remarks = '',
  });
}
