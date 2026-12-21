// ignore_for_file: prefer_initializing_formals

import '../../domain/entities/shop_entities.dart';
import '../../domain/errors/pos_failure.dart';
import '../../domain/repositories/auth_repository.dart';
import '../local/auth_local_store.dart';
import '../local/session_preferences.dart';
import '../remote/dio_auth_api_client.dart';

/// Authentication repository.
/// Live server only: account login, staff PIN login and manager PIN checks
/// go through the server. POS data (local database, seed data) is not
/// touched here.
class AuthRepositoryImpl implements AuthRepository {
  AuthRepositoryImpl({
    required this.preferences,
    required AuthLocalStore authStore,
    required DioAuthApiClient apiClient,
  }) : _authStore = authStore,
       _apiClient = apiClient;

  final SessionPreferences preferences;
  final AuthLocalStore _authStore;
  final DioAuthApiClient _apiClient;

  @override
  Future<bool> hasSavedSession() async {
    final saved = await _authStore.loadSession();
    return saved != null && saved.token.isNotEmpty;
  }

  @override
  Future<UserSession> login({
    required String email,
    required String password,
  }) async {
    final session = await _apiClient.login(email: email, password: password);
    await _saveSession(session);
    return session;
  }

  @override
  Future<UserSession> restoreSession() async {
    final saved = await _authStore.loadSession();
    if (saved == null || saved.token.isEmpty) {
      throw const PosException('No saved session.');
    }

    try {
      final session = await _apiClient.restoreSession(
        token: saved.token,
        preferredTenantId: saved.tenantId,
        preferredCounterId: saved.counterId,
      );
      await _saveSession(session);
      return session;
    } on PosException catch (e) {
      // Allow offline start so the account grace period can be applied.
      if (e.code == 'NETWORK_ERROR') {
        final cached = await _authStore.loadUserSession();
        if (cached != null) return cached;
      }
      rethrow;
    }
  }

  @override
  Future<List<StaffMember>> getStaffDirectory() async {
    final saved = await _authStore.loadSession();
    if (saved == null || saved.token.isEmpty) return const [];
    return _apiClient.fetchStaffDirectory(
      token: saved.token,
      tenantId: saved.tenantId ?? '',
    );
  }

  @override
  Future<UserSession> loginWithPin({
    required String pin,
    UserSession? currentSession,
  }) async {
    final normalizedPin = pin.trim();
    final saved = await _authStore.loadSession();
    final session = await _apiClient.loginWithPin(
      pin: normalizedPin,
      token: currentSession?.token ?? saved?.token,
      tenantId: currentSession?.shop.id ?? saved?.tenantId,
      counterId: currentSession?.counter.id ?? saved?.counterId,
    );
    await _saveSession(session);
    return session;
  }

  @override
  Future<StaffMember> verifyManagerPin({required String pin}) async {
    final normalizedPin = pin.trim();
    final saved = await _authStore.loadSession();
    if (saved == null || saved.token.isEmpty) {
      throw const PosException(
        'Manager PIN စစ်ဆေးရန် အကောင့်ဝင်ရန် လိုအပ်ပါသည်။',
      );
    }
    final staff = await _apiClient.verifyManagerPin(
      pin: normalizedPin,
      token: saved.token,
      tenantId: saved.tenantId,
    );
    if (!staff.role.isManagerOrOwner) {
      throw const PosException(
        'ဤလုပ်ဆောင်ချက်အတွက် Manager သို့မဟုတ် Owner PIN လိုအပ်ပါသည်။',
      );
    }
    return staff;
  }

  @override
  Future<void> logout() async {
    await _authStore.clearSession();
    await _authStore.clearPlatformCache();
  }

  Future<void> _saveSession(UserSession session) async {
    await _authStore.saveSession(
      token: session.token,
      tenantId: session.shop.id,
      counterId: session.counter.id,
    );
    await _authStore.saveUserSession(session);
  }
}
