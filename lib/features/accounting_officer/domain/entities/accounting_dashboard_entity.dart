class AccountingChecklistItemEntity {
  final String title;
  final String status;

  const AccountingChecklistItemEntity({
    required this.title,
    required this.status,
  });
}

class LedgerSummaryItemEntity {
  final String accountName;
  final String accountCode;
  final double debitBalance;
  final double creditBalance;

  const LedgerSummaryItemEntity({
    required this.accountName,
    required this.accountCode,
    required this.debitBalance,
    required this.creditBalance,
  });
}

class AccountingDashboardEntity {
  final String officerName;
  final String roleTitle;
  final int pendingReviewCount;
  final int approvedCount;
  final int inProgressCount;
  final int completedCount;
  final double totalAssets;
  final double totalLiabilities;
  final double totalEquity;
  final double monthlyNetIncome;
  final String financialStatusLabel;
  final List<AccountingChecklistItemEntity> workflowChecklist;
  final List<LedgerSummaryItemEntity> ledgerSummaries;

  const AccountingDashboardEntity({
    required this.officerName,
    required this.roleTitle,
    required this.pendingReviewCount,
    required this.approvedCount,
    required this.inProgressCount,
    required this.completedCount,
    required this.totalAssets,
    required this.totalLiabilities,
    required this.totalEquity,
    required this.monthlyNetIncome,
    required this.financialStatusLabel,
    required this.workflowChecklist,
    required this.ledgerSummaries,
  });
}
