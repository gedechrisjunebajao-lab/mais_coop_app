import '../entities/cashier_dashboard_entity.dart';

abstract interface class CashierRepository {
  Future<CashierDashboardEntity> getDashboard();
  Future<List<Map<String, dynamic>>> getApplications();
  Future<void> updateApplicationStatus({
    required String loanId,
    required String status,
    String remarks = '',
  });
  Future<void> releaseLoan({
    required String loanId,
    required double releasedAmount,
    String? nextDueDate,
  });
}
