class PassbookActivityEntity {
  final String title;
  final String date;
  final double amount;
  final bool isDeduction;
  final String status;
  final String referenceNumber;

  const PassbookActivityEntity({
    required this.title,
    required this.date,
    required this.amount,
    required this.isDeduction,
    required this.status,
    this.referenceNumber = '',
  });
}

class MemberEntity {
  final String id;
  final String accountNumber;
  final String coopName;
  final String fullName;
  final String email;
  final String phoneNumber;
  final String position;
  final String membershipStatus;
  final double shareCapital;
  final double savingsBalance;
  final double activeLoanBalance;
  final List<PassbookActivityEntity> recentActivities;

  const MemberEntity({
    required this.id,
    required this.accountNumber,
    required this.coopName,
    required this.fullName,
    required this.email,
    required this.phoneNumber,
    required this.position,
    required this.membershipStatus,
    required this.shareCapital,
    required this.savingsBalance,
    required this.activeLoanBalance,
    required this.recentActivities,
  });
}
