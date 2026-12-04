import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/authorization/access_control.dart';
import '../core/navigation/module_registry.dart';
import '../core/network/api_config.dart';
import '../core/network/permissions_service.dart';

import '../features/accounting_officer/presentation/screens/accounting_dashboard_screen.dart';
import '../features/accounting_officer/presentation/screens/gltx_workspace_screen.dart';
import '../features/auth/domain/entities/user_entity.dart';
import '../features/auth/domain/repositories/auth_repository.dart';
import '../features/auth/presentation/screens/login_screen.dart';
import '../features/auth/presentation/sign_up_screen.dart';
import '../features/bookkeeping_officer/presentation/screens/bookkeeping_dashboard_screen.dart';
import '../features/cashier/presentation/screens/cashier_dashboard_screen.dart';
import '../features/employee/presentation/screens/employee_dashboard_screen.dart';
import '../features/head_admin/presentation/screens/head_admin_dashboard_screen.dart';
import '../features/head_admin/presentation/screens/head_admin_workspace_screens.dart';
import '../features/loan_officer/presentation/screens/loan_officer_dashboard_screen.dart';
import '../features/loans/presentation/screens/lpat_workspace_screen.dart';
import '../features/member/presentation/screens/member_dashboard_screen.dart';
import '../features/member/presentation/screens/check_eligibility_screen.dart';
import '../features/member/presentation/screens/loan_consultation_screen.dart';
import '../features/member/presentation/screens/loan_application_step1_screen.dart';
import '../features/member/presentation/screens/loan_application_step2_screen.dart';
import '../features/member/presentation/screens/loan_application_step3_screen.dart';
import '../features/member/presentation/screens/loan_application_success_screen.dart';
import '../features/staging/presentation/screens/staging_portal_screen.dart';
import '../features/treasury/presentation/screens/cocix_workspace_screen.dart';
import '../features/treasury/presentation/screens/vtx_workspace_screen.dart';
import '../features/it_admin/presentation/screens/it_admin_dashboard_screen.dart';
import '../features/workspace/presentation/screens/module_catalogue_screen.dart';
import '../features/workspace/presentation/screens/module_workspace_screen.dart';
import 'dependency_injection.dart';

const loginPath = '/login';

extension UserRoleRoute on UserRole {
  String get routePath => switch (this) {
    UserRole.member => '/member-dashboard',
    UserRole.employee => '/employee-dashboard',
    UserRole.loanOfficer => '/loan-officer-dashboard',
    UserRole.accountingOfficer => '/accounting-dashboard',
    UserRole.bookkeepingOfficer => '/bookkeeping-dashboard',
    UserRole.cashier => '/cashier-dashboard',
    UserRole.headAdmin => '/admin-dashboard',
    UserRole.itAdmin => '/it-admin-dashboard',
  };
}

const Set<String> _memberOnlyPaths = {
  '/check-eligibility',
  '/loan-consultation',
  '/loan-app-step1',
  '/loan-app-step2',
  '/loan-app-step3',
  '/loan-app-success',
};

UserRole? _roleForPath(String path) {
  for (final role in UserRole.values) {
    if (role.routePath == path) {
      return role;
    }
  }
  if (path.startsWith('/admin-dashboard/')) {
    return UserRole.headAdmin;
  }
  return null;
}

final GoRouter globalRouter = GoRouter(
  initialLocation: loginPath,
  redirect: (context, state) async {
    final path = state.uri.path;
    final currentRole = await getIt<AuthRepository>().getCurrentRole();
    final requestedRole = _roleForPath(path);

    if (path == '/portal-access' && !ApiConfig.stagingUiEnabled) {
      return loginPath;
    }

    if (path == loginPath) {
      return currentRole?.routePath;
    }

    if (_memberOnlyPaths.contains(path)) {
      if (currentRole == null) return loginPath;
      return currentRole == UserRole.member ? null : currentRole.routePath;
    }

    if (path == '/modules' || path.startsWith('/modules/')) {
      if (currentRole == null) return loginPath;
      final resolution = await getIt<PermissionsService>().resolveAccess(currentRole);
      final access = resolution.access;
      if (path == '/modules') {
        return access.canBrowseModules ? null : currentRole.routePath;
      }
      final module = moduleBySegment(path.substring('/modules/'.length));
      if (module == null || !access.canView(module.code)) {
        return '/modules';
      }
      return null;
    }

    if (requestedRole != null) {
      if (currentRole == null) {
        return loginPath;
      }
      if (currentRole != requestedRole) {
        return currentRole.routePath;
      }
      return null;
    }

    return null;
  },
  routes: [
    GoRoute(path: '/', redirect: (context, state) => loginPath),
    GoRoute(path: loginPath, builder: (context, state) => const LoginScreen()),
    GoRoute(
      path: '/sign-up',
      builder: (context, state) => const SignUpScreen(),
    ),
    GoRoute(
      path: '/member-dashboard',
      builder: (context, state) => const MemberDashboardScreen(),
    ),
    GoRoute(
      path: '/employee-dashboard',
      builder: (context, state) => const EmployeeDashboardScreen(),
    ),
    GoRoute(
      path: '/loan-officer-dashboard',
      builder: (context, state) => const LoanOfficerDashboardScreen(),
    ),
    GoRoute(
      path: '/accounting-dashboard',
      builder: (context, state) => const AccountingDashboardScreen(),
    ),
    GoRoute(
      path: '/bookkeeping-dashboard',
      builder: (context, state) => const BookkeepingDashboardScreen(),
    ),
    GoRoute(
      path: '/cashier-dashboard',
      builder: (context, state) => const CashierDashboardScreen(),
    ),
    GoRoute(
      path: '/admin-dashboard',
      builder: (context, state) => const HeadAdminDashboardScreen(),
    ),
    GoRoute(
      path: '/it-admin-dashboard',
      builder: (context, state) => const ItAdminDashboardScreen(),
    ),
    GoRoute(
      path: '/modules',
      builder: (context, state) => const ModuleCatalogueScreen(),
    ),
    GoRoute(
      path: '/modules/:segment',
      builder: (context, state) {
        final module = moduleBySegment(state.pathParameters['segment'] ?? '');
        if (module == null) return const ModuleCatalogueScreen();
        return switch (module.code) {
          '03' => const VtxWorkspaceScreen(),
          '04' => const CocixWorkspaceScreen(),
          '05' => const GltxWorkspaceScreen(),
          '06' => const LpatWorkspaceScreen(),
          _ => ModuleWorkspaceScreen(module: module),
        };
      },
    ),
    GoRoute(
      path: '/admin-dashboard/approvals',
      builder: (context, state) =>
          const Scaffold(appBar: null, body: HeadAdminApprovalsScreen()),
    ),
    GoRoute(
      path: '/admin-dashboard/loans',
      builder: (context, state) =>
          const Scaffold(appBar: null, body: HeadAdminLoansScreen()),
    ),
    GoRoute(
      path: '/admin-dashboard/members',
      builder: (context, state) =>
          const Scaffold(appBar: null, body: HeadAdminMembersScreen()),
    ),
    GoRoute(
      path: '/admin-dashboard/employees',
      builder: (context, state) =>
          const Scaffold(appBar: null, body: HeadAdminEmployeesScreen()),
    ),
    GoRoute(
      path: '/admin-dashboard/transactions',
      builder: (context, state) =>
          const Scaffold(appBar: null, body: HeadAdminTransactionsScreen()),
    ),
    GoRoute(
      path: '/admin-dashboard/reports',
      builder: (context, state) =>
          const Scaffold(appBar: null, body: HeadAdminReportsScreen()),
    ),
    GoRoute(
      path: '/admin-dashboard/notifications',
      builder: (context, state) =>
          const Scaffold(appBar: null, body: HeadAdminNotificationsScreen()),
    ),
    GoRoute(
      path: '/admin-dashboard/applications/:appId',
      builder: (context, state) => HeadAdminApplicationReviewScreen(
        appId: state.pathParameters['appId']!,
      ),
    ),
    GoRoute(
      path: '/check-eligibility',
      builder: (context, state) => const CheckEligibilityScreen(),
    ),
    GoRoute(
      path: '/loan-consultation',
      builder: (context, state) => const LoanConsultationScreen(),
    ),
    GoRoute(
      path: '/loan-app-step1',
      builder: (context, state) => const LoanApplicationStep1Screen(),
    ),
    GoRoute(
      path: '/loan-app-step2',
      builder: (context, state) => const LoanApplicationStep2Screen(),
    ),
    GoRoute(
      path: '/loan-app-step3',
      builder: (context, state) => const LoanApplicationStep3Screen(),
    ),
    GoRoute(
      path: '/loan-app-success',
      builder: (context, state) => const LoanApplicationSuccessScreen(),
    ),
    GoRoute(
      path: '/portal-access',
      builder: (context, state) => const StagingPortalScreen(),
    ),
  ],
);

Future<void> performSafeLogout(BuildContext context) async {
  final returnToPortal =
      getIt<SharedPreferences>().getBool('auth_is_staging') ?? false;
  final cleared = await getIt<AuthRepository>().logout();
  if (!context.mounted) {
    return;
  }

  if (!cleared) {
    _showAuthError(
      context,
      'Logout could not clear local session data. Please try again.',
    );
    return;
  }

  if (GoRouter.maybeOf(context) != null) {
    context.go(returnToPortal ? '/portal-access' : loginPath);
  }
}

void _showAuthError(BuildContext context, String message) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));
}
