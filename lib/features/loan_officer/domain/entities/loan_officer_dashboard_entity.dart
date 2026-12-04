class WorkflowChecklistItemEntity {
  final String title;
  final String status;

  const WorkflowChecklistItemEntity({
    required this.title,
    required this.status,
  });
}

class LoanReviewRecordEntity {
  final String appId;
  final String applicantName;
  final String department;
  final String loanType;
  final double amount;
  final String status;

  const LoanReviewRecordEntity({
    required this.appId,
    required this.applicantName,
    required this.department,
    required this.loanType,
    required this.amount,
    required this.status,
  });
}

class LoanOfficerDashboardEntity {
  final String officerName;
  final String roleTitle;
  final int pendingReviewCount;
  final int approvedCount;
  final int inProgressCount;
  final int completedCount;
  final List<WorkflowChecklistItemEntity> workflowChecklist;
  final List<LoanReviewRecordEntity> loanReviewRecords;

  const LoanOfficerDashboardEntity({
    required this.officerName,
    required this.roleTitle,
    required this.pendingReviewCount,
    required this.approvedCount,
    required this.inProgressCount,
    required this.completedCount,
    required this.workflowChecklist,
    required this.loanReviewRecords,
  });
}
