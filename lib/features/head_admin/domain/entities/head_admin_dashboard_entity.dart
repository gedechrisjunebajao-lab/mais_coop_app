class HeadAdminChecklistItemEntity {
  final String title;
  final String status;

  const HeadAdminChecklistItemEntity({
    required this.title,
    required this.status,
  });
}

class SystemAuditLogEntity {
  final String timestamp;
  final String username;
  final String actionTriggered;
  final String severityLevel;

  const SystemAuditLogEntity({
    required this.timestamp,
    required this.username,
    required this.actionTriggered,
    required this.severityLevel,
  });
}

class HeadAdminDashboardEntity {
  final String adminName;
  final String roleTitle;
  final int activeEmployeesCount;
  final int totalCoopMembers;
  final int systemAlertsCount;
  final String systemStatus;
  final int pendingReviewCount;
  final int approvedCount;
  final int inProgressCount;
  final int completedCount;
  final List<HeadAdminChecklistItemEntity> workflowChecklist;
  final List<SystemAuditLogEntity> auditLogs;

  const HeadAdminDashboardEntity({
    required this.adminName,
    required this.roleTitle,
    required this.activeEmployeesCount,
    required this.totalCoopMembers,
    required this.systemAlertsCount,
    required this.systemStatus,
    required this.pendingReviewCount,
    required this.approvedCount,
    required this.inProgressCount,
    required this.completedCount,
    required this.workflowChecklist,
    required this.auditLogs,
  });
}
