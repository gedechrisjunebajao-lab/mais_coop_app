import '../entities/bookkeeping_dashboard_entity.dart';

abstract interface class BookkeepingRepository {
  Future<BookkeepingDashboardEntity> getDashboard();
  Future<List<Map<String, dynamic>>> getApplications();
  Future<void> updateApplicationStatus({
    required String loanId,
    required String status,
    String remarks = '',
  });
}
