class CashierChecklistItemEntity {
  final String title;
  final String status;

  const CashierChecklistItemEntity({required this.title, required this.status});
}

class CashierTransactionQueueEntity {
  final String receiptId;
  final String memberName;
  final String transactionType;
  final double amount;
  final String timestamp;

  const CashierTransactionQueueEntity({
    required this.receiptId,
    required this.memberName,
    required this.transactionType,
    required this.amount,
    required this.timestamp,
  });
}

class CashierDashboardEntity {
  final String cashierName;
  final String roleTitle;
  final String terminalId;
  final double liveDrawerTally;
  final double vaultBalance;
  final int activeQueueCount;
  final int pendingReviewCount;
  final int approvedCount;
  final int inProgressCount;
  final int completedCount;
  final List<CashierChecklistItemEntity> workflowChecklist;
  final List<CashierTransactionQueueEntity> activeTransactions;

  const CashierDashboardEntity({
    required this.cashierName,
    required this.roleTitle,
    required this.terminalId,
    required this.liveDrawerTally,
    required this.vaultBalance,
    required this.activeQueueCount,
    required this.pendingReviewCount,
    required this.approvedCount,
    required this.inProgressCount,
    required this.completedCount,
    required this.workflowChecklist,
    required this.activeTransactions,
  });
}
