class BookkeepingChecklistItemEntity {
  final String title;
  final String status;

  const BookkeepingChecklistItemEntity({
    required this.title,
    required this.status,
  });
}

class UnpostedTransactionEntity {
  final String referenceNumber;
  final String dateSubmitted;
  final String accountCategory;
  final String description;
  final double entryAmount;

  const UnpostedTransactionEntity({
    required this.referenceNumber,
    required this.dateSubmitted,
    required this.accountCategory,
    required this.description,
    required this.entryAmount,
  });
}

class BookkeepingDashboardEntity {
  final String bookkeeperName;
  final String roleTitle;
  final int pendingPostingsCount;
  final int verifiedJournalEntriesCount;
  final double dailyTransactionTotal;
  final int pendingReviewCount;
  final int approvedCount;
  final int inProgressCount;
  final int completedCount;
  final List<BookkeepingChecklistItemEntity> workflowChecklist;
  final List<UnpostedTransactionEntity> unpostedTransactions;

  const BookkeepingDashboardEntity({
    required this.bookkeeperName,
    required this.roleTitle,
    required this.pendingPostingsCount,
    required this.verifiedJournalEntriesCount,
    required this.dailyTransactionTotal,
    required this.pendingReviewCount,
    required this.approvedCount,
    required this.inProgressCount,
    required this.completedCount,
    required this.workflowChecklist,
    required this.unpostedTransactions,
  });
}
