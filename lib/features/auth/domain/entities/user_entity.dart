enum UserRole {
  member,
  employee,
  loanOfficer,
  accountingOfficer,
  bookkeepingOfficer,
  cashier,
  headAdmin,
  /// Requirement: System Requirement - Mais Coop.docx - IT Admin role
  itAdmin,
}

extension UserRolePresentation on UserRole {
  String get displayName => switch (this) {
        UserRole.member => 'Member',
        UserRole.employee => 'Employee',
        UserRole.loanOfficer => 'Loan Officer',
        UserRole.accountingOfficer => 'Accounting Officer',
        UserRole.bookkeepingOfficer => 'Bookkeeping Officer',
        UserRole.cashier => 'Cashier',
        UserRole.headAdmin => 'Head Admin',
        UserRole.itAdmin => 'IT Admin',
      };
}

class UserEntity {
  final String id;
  final String displayName;
  final UserRole role;

  const UserEntity({
    required this.id,
    required this.displayName,
    required this.role,
  });
}
