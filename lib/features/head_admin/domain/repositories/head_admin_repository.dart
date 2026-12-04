import '../entities/head_admin_dashboard_entity.dart';

abstract interface class HeadAdminRepository {
  Future<HeadAdminDashboardEntity> getDashboard();
  Future<List<Map<String, dynamic>>> getApplications();
  Future<void> updateApplicationStatus({
    required String loanId,
    required String status,
    String remarks = '',
    double? approvedAmount,
  });
}
