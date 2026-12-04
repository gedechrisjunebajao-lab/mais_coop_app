class EmployeeTaskEntity {
  final String title;
  final String status;

  const EmployeeTaskEntity({
    required this.title,
    required this.status,
  });
}

class EmployeeDashboardEntity {
  final String employeeName;
  final String roleTitle;
  final int pendingTasksCount;
  final int completedTasksCount;
  final List<EmployeeTaskEntity> tasks;

  const EmployeeDashboardEntity({
    required this.employeeName,
    required this.roleTitle,
    required this.pendingTasksCount,
    required this.completedTasksCount,
    required this.tasks,
  });
}
