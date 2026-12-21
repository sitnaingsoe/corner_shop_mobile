import '../entities/shop_entities.dart';

/// Authentication and staff session repository.
/// Account/license data comes from Platform Admin through
/// [PlatformAccountRepository]; POS data is not used here.
abstract class AuthRepository {
  Future<bool> hasSavedSession();

  Future<UserSession> login({required String email, required String password});

  Future<UserSession> loginWithPin({
    required String pin,
    UserSession? currentSession,
  });

  Future<StaffMember> verifyManagerPin({required String pin});

  Future<List<StaffMember>> getStaffDirectory();

  Future<UserSession> restoreSession();

  Future<void> logout();
}
