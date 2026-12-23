// ignore_for_file: prefer_initializing_formals

import '../../domain/entities/shop_entities.dart';
import '../../domain/errors/pos_failure.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../domain/utils/pin_hash.dart';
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
    await _cacheStaffPins(session.shop.id);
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
      await _cacheStaffPins(session.shop.id);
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
    final tenantId = currentSession?.shop.id ?? saved?.tenantId;
    try {
      final session = await _apiClient.loginWithPin(
        pin: normalizedPin,
        token: currentSession?.token ?? saved?.token,
        tenantId: currentSession?.shop.id ?? saved?.tenantId,
        counterId: currentSession?.counter.id ?? saved?.counterId,
      );
      await _saveSession(session);
      await _cacheStaffPins(session.shop.id);
      return session;
    } on PosException catch (e) {
      if (e.code != 'NETWORK_ERROR') rethrow;
      // Offline: check the PIN against the staff PIN hashes cached in secure
      // storage from the last online login.
      final staff = await _findCachedStaffByPin(
        normalizedPin,
        tenantId: tenantId,
      );
      if (staff == null) {
        throw const PosException('PIN နံပါတ် မှားယွင်းနေပါသည်။');
      }
      final base =
          currentSession ?? await _authStore.loadUserSession();
      if (base == null) {
        throw const PosException(
          'အော့ဖ်လိုင်းတွင် PIN ဖြင့်ဝင်ရန် ဦးစွာ အင်တာနက်ဖြင့် တစ်ကြိမ်ဝင်ရောက်ရန် လိုအပ်ပါသည်။',
        );
      }
      final session = UserSession(
        userId: staff.userId,
        email: staff.email,
        fullName: staff.fullName,
        role: staff.role,
        token: base.token,
        shop: base.shop,
        counter: base.counter,
      );
      await _saveSession(session);
      return session;
    }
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
    StaffMember staff;
    try {
      staff = await _apiClient.verifyManagerPin(
        pin: normalizedPin,
        token: saved.token,
        tenantId: saved.tenantId,
      );
    } on PosException catch (e) {
      if (e.code != 'NETWORK_ERROR') rethrow;
      final cached = await _findCachedStaffByPin(
        normalizedPin,
        tenantId: saved.tenantId,
      );
      if (cached == null) {
        throw const PosException('Manager PIN မှားယွင်းနေပါသည်။');
      }
      staff = StaffMember(
        userId: cached.userId,
        email: cached.email,
        fullName: cached.fullName,
        role: cached.role,
        pin: '',
        pinHash: cached.pinHash,
      );
    }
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

  /// Fetches the shop staff directory and stores their PIN hashes in secure
  /// storage for offline PIN login and manager PIN checks. Network errors are
  /// ignored so login still works when the server directory is unavailable.
  Future<void> _cacheStaffPins(String tenantId) async {
    try {
      final staff = await getStaffDirectory();
      if (staff.isEmpty) return;
      final previous = await _authStore.loadStaffPinCache();
      final oldHashes = <String, String>{
        if (previous != null)
          for (final entry in previous.staff) entry.userId: entry.pinHash,
      };
      final entries = <CachedStaffPin>[];
      for (final member in staff) {
        var pinHash = member.pinHash.trim();
        if (pinHash.isEmpty && member.pin.trim().isNotEmpty) {
          pinHash = hashPin(member.pin);
        }
        if (pinHash.isEmpty) {
          pinHash = oldHashes[member.userId] ?? '';
        }
        if (pinHash.isEmpty) continue;
        entries.add(
          CachedStaffPin(
            userId: member.userId,
            email: member.email,
            fullName: member.fullName,
            role: member.role,
            pinHash: pinHash,
          ),
        );
      }
      if (entries.isEmpty) return;
      await _authStore.saveStaffPinCache(
        StaffPinCache(tenantId: tenantId, staff: entries),
      );
    } catch (_) {
      // Offline or server error: keep the previous cached hashes.
    }
  }

  /// Finds a cached staff member whose PIN hash matches [pin] for [tenantId].
  Future<CachedStaffPin?> _findCachedStaffByPin(
    String pin, {
    String? tenantId,
  }) async {
    final cache = await _authStore.loadStaffPinCache();
    if (cache == null || cache.staff.isEmpty) return null;
    if (tenantId != null &&
        tenantId.isNotEmpty &&
        cache.tenantId.isNotEmpty &&
        cache.tenantId != tenantId) {
      return null;
    }
    for (final entry in cache.staff) {
      if (pinMatchesHash(pin, entry.pinHash)) return entry;
    }
    return null;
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
