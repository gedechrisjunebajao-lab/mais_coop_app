import 'package:get_it/get_it.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/auth/data/data_sources/auth_local_data_source.dart';
import '../features/auth/data/repositories/auth_repository_impl.dart';
import '../features/auth/domain/repositories/auth_repository.dart';
import '../core/network/coop_api_client.dart';
import '../core/network/permissions_service.dart';
import '../features/accounting_officer/data/gltx_repository.dart';
import '../features/accounting_officer/data/repositories/staging_accounting_repository.dart';
import '../features/accounting_officer/domain/repositories/accounting_repository.dart';
import '../features/bookkeeping_officer/data/repositories/staging_bookkeeping_repository.dart';
import '../features/bookkeeping_officer/domain/repositories/bookkeeping_repository.dart';
import '../features/cashier/data/repositories/staging_cashier_repository.dart';
import '../features/cashier/domain/repositories/cashier_repository.dart';
import '../features/head_admin/data/repositories/staging_head_admin_repository.dart';
import '../features/head_admin/domain/repositories/head_admin_repository.dart';
import '../features/loan_officer/data/repositories/staging_loan_officer_repository.dart';
import '../features/loan_officer/domain/repositories/loan_officer_repository.dart';
import '../features/loans/data/lpat_repository.dart';
import '../features/member/data/repositories/staging_member_repository.dart';
import '../features/member/domain/repositories/member_repository.dart';
import '../features/staging/data/repositories/staging_portal_repository.dart';
import '../features/treasury/data/treasury_repository.dart';

final sl = GetIt.instance;
final getIt = sl;

Future<void> setupDependencyInjection() async {
  if (!sl.isRegistered<SharedPreferences>()) {
    final preferences = await SharedPreferences.getInstance();
    sl.registerSingleton<SharedPreferences>(preferences);
  }

  if (!sl.isRegistered<AuthLocalDataSource>()) {
    sl.registerLazySingleton<AuthLocalDataSource>(
      () => AuthLocalDataSourceImpl(sl<SharedPreferences>()),
    );
  }

  if (!sl.isRegistered<AuthRepository>()) {
    sl.registerLazySingleton<AuthRepository>(
      () => AuthRepositoryImpl(sl<AuthLocalDataSource>()),
    );
  }

  if (!sl.isRegistered<PermissionsService>()) {
    sl.registerLazySingleton<PermissionsService>(
      () => PermissionsService(storage: sl<AuthLocalDataSource>()),
    );
  }

  if (!sl.isRegistered<StagingPortalRepository>()) {
    sl.registerLazySingleton<StagingPortalRepository>(
      () => StagingPortalRepository(sl<SharedPreferences>()),
    );
  }

  if (!sl.isRegistered<MemberRepository>()) {
    sl.registerLazySingleton<MemberRepository>(StagingMemberRepository.new);
  }
  if (!sl.isRegistered<LoanOfficerRepository>()) {
    sl.registerLazySingleton<LoanOfficerRepository>(
      StagingLoanOfficerRepository.new,
    );
  }
  if (!sl.isRegistered<AccountingRepository>()) {
    sl.registerLazySingleton<AccountingRepository>(
      StagingAccountingRepository.new,
    );
  }
  if (!sl.isRegistered<BookkeepingRepository>()) {
    sl.registerLazySingleton<BookkeepingRepository>(
      StagingBookkeepingRepository.new,
    );
  }
  if (!sl.isRegistered<CashierRepository>()) {
    sl.registerLazySingleton<CashierRepository>(StagingCashierRepository.new);
  }
  if (!sl.isRegistered<HeadAdminRepository>()) {
    sl.registerLazySingleton<HeadAdminRepository>(
      StagingHeadAdminRepository.new,
    );
  }
  if (!sl.isRegistered<CoopApiClient>()) {
    sl.registerLazySingleton<CoopApiClient>(CoopApiClient.new);
  }
  if (!sl.isRegistered<TreasuryRepository>()) {
    sl.registerLazySingleton<TreasuryRepository>(
      () => TreasuryRepository(apiClient: sl<CoopApiClient>()),
    );
  }
  if (!sl.isRegistered<GltxRepository>()) {
    sl.registerLazySingleton<GltxRepository>(
      () => GltxRepository(apiClient: sl<CoopApiClient>()),
    );
  }
  if (!sl.isRegistered<LpatRepository>()) {
    sl.registerLazySingleton<LpatRepository>(
      () => LpatRepository(apiClient: sl<CoopApiClient>()),
    );
  }
}
