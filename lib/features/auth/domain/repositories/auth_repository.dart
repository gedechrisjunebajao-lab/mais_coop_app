import '../entities/user_entity.dart';

abstract class AuthRepository {
  Future<bool> logout();

  Future<String?> login(String email, String password);

  Future<String?> register(String fullName, String email, String password);

  Future<UserRole?> getCurrentRole();
}
