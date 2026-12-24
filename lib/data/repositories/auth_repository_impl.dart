// ignore_for_file: prefer_initializing_formals

import '../../domain/entities/pos_enums.dart';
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

  /// Wrong PIN tries allowed before a temporary lockout.
  static const int maxPinAttempts = 5;
  static const Duration pinLockDuration = Duration(minutes: 5);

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
    await _cacheStaffCredential(session);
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
      await _cacheStaffCredential(session);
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
    await _ensurePinNotLocked();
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
      await _clearPinFailures();
      await _saveSession(session);
      await _cacheStaffCredential(session);
      await _cacheStaffPins(session.shop.id);
      return session;
    } on PosException catch (e) {
      if (e.code != 'NETWORK_ERROR') {
        await _recordPinFailure();
        rethrow;
      }
      // Offline: check the PIN against the staff PIN hashes cached in secure
      // storage from the last online login.
      final staff = await _findCachedStaffByPin(
        normalizedPin,
        tenantId: tenantId,
      );
      if (staff == null) {
        await _recordPinFailure();
        throw const PosException('PIN နံပါတ် မှားယွင်းနေပါသည်။');
      }
      final base =
          currentSession ?? await _authStore.loadUserSession();
      if (base == null) {
        throw const PosException(
          'အော့ဖ်လိုင်းတွင် PIN ဖြင့်ဝင်ရန် ဦးစွာ အင်တာနက်ဖြင့် တစ်ကြိမ်ဝင်ရောက်ရန် လိုအပ်ပါသည်။',
        );
      }
      // Never reuse another staff's token. This staff needs their own token
      // and role saved from an earlier online login.
      final credential = await _findStaffCredential(
        staff.userId,
        tenantId: base.shop.id,
      );
      if (credential == null) {
        await _clearPinFailures();
        throw PosException(
          'အော့ဖ်လိုင်းတွင် ${staff.fullName} ဖြင့် ဝင်ရန် ဦးစွာ အင်တာနက်ဖြင့် '
          'ဤဝန်ထမ်းအကောင့်ကို တစ်ကြိမ်ဝင်ရောက်ရန် လိုအပ်ပါသည်။',
          code: 'STAFF_OFFLINE_LOGIN_REQUIRED',
        );
      }
      final session = UserSession(
        userId: staff.userId,
        email: staff.email,
        fullName: staff.fullName,
        role: credential.role,
        token: credential.token,
        shop: base.shop,
        counter: base.counter,
      );
      await _clearPinFailures();
      await _saveSession(session);
      return session;
    }
  }

  @override
  Future<StaffMember> verifyManagerPin({required String pin}) async {
    await _ensurePinNotLocked();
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
      if (e.code != 'NETWORK_ERROR') {
        await _recordPinFailure();
        rethrow;
      }
      final cached = await _findCachedStaffByPin(
        normalizedPin,
        tenantId: saved.tenantId,
      );
      if (cached == null) {
        await _recordPinFailure();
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
    await _clearPinFailures();
    return staff;
  }

  @override
  Future<void> logout() async {
    await _authStore.clearSession();
    await _authStore.clearPlatformCache();
    await _authStore.clearStaffCredentialCache();
  }

  Future<void> _ensurePinNotLocked() async {
    final state = await _authStore.loadPinAttemptState();
    final lockedUntil = state?.lockedUntil;
    if (lockedUntil == null) return;
    final now = DateTime.now();
    if (!now.isBefore(lockedUntil)) return;
    final minutes = (lockedUntil.difference(now).inSeconds / 60).ceil();
    throw PosException(
      'PIN မှားယွင်းမှု များသဖြင့် $minutes မိနစ်ခန့် စောင့်ပြီးမှ ထပ်ကြိုးစားပါ။',
      code: 'PIN_LOCKED',
    );
  }

  Future<void> _recordPinFailure() async {
    final previous = await _authStore.loadPinAttemptState();
    final attempts = (previous?.failedAttempts ?? 0) + 1;
    if (attempts >= maxPinAttempts) {
      await _authStore.savePinAttemptState(
        PinAttemptState(
          failedAttempts: 0,
          lockedUntil: DateTime.now().add(pinLockDuration),
        ),
      );
      return;
    }
    await _authStore.savePinAttemptState(
      PinAttemptState(failedAttempts: attempts),
    );
  }

  Future<void> _clearPinFailures() async {
    await _authStore.savePinAttemptState(
      const PinAttemptState(failedAttempts: 0),
    );
  }

  /// Saves this staff member's own token and role for offline PIN login.
  Future<void> _cacheStaffCredential(UserSession session) async {
    final existing = await _authStore.loadStaffCredentialCache();
    final entries = <CachedStaffCredential>[
      if (existing != null && existing.tenantId == session.shop.id)
        for (final entry in existing.entries)
          if (entry.userId != session.userId) entry,
      CachedStaffCredential(
        userId: session.userId,
        token: session.token,
        role: session.role,
      ),
    ];
    await _authStore.saveStaffCredentialCache(
      StaffCredentialCache(tenantId: session.shop.id, entries: entries),
    );
  }

  Future<CachedStaffCredential?> _findStaffCredential(
    String userId, {
    required String tenantId,
  }) async {
    final cache = await _authStore.loadStaffCredentialCache();
    if (cache == null || cache.entries.isEmpty) return null;
    if (cache.tenantId.isNotEmpty &&
        tenantId.isNotEmpty &&
        cache.tenantId != tenantId) {
      return null;
    }
    for (final entry in cache.entries) {
      if (entry.userId == userId && entry.token.isNotEmpty) return entry;
    }
    return null;
  }

  /// Fetches the shop staff directory and stores their PIN hashes in secure
  /// storage for offline PIN login and manager PIN checks. Network errors are
  /// ignored so login still works when the server directory is unavailable.
  Future<void> _cacheStaffPins(String tenantId) async {
    try {
      final staff = await getStaffDirectory();
      if (staff.isEmpty) {
        // The server says this shop has no staff. Remove old cached PINs and
        // offline credentials so removed staff cannot sign in offline.
        await _authStore.clearStaffPinCache();
        await _authStore.removeStaffCredentialsExcept(
          tenantId: tenantId,
          userIds: const {},
        );
        return;
      }
      final previous = await _authStore.loadStaffPinCache();
      final oldEntries = <String, CachedStaffPin>{
        if (previous != null)
          for (final entry in previous.staff) entry.userId: entry,
      };
      final entries = <CachedStaffPin>[];
      for (final member in staff) {
        var pinHash = member.pinHash.trim();
        var pinVersion = member.pinVersion.trim();
        if (pinHash.isEmpty && member.pin.trim().isNotEmpty) {
          pinHash = hashPin(member.pin);
        }
        if (pinHash.isEmpty) {
          // The server did not send a new hash. Reuse the cached hash only
          // when the PIN did not change. A different PIN version means the
          // PIN changed, so the old hash is dropped and the staff must sign in
          // online again.
          final old = oldEntries[member.userId];
          if (old != null) {
            final versionChanged =
                pinVersion.isNotEmpty &&
                old.pinVersion.isNotEmpty &&
                pinVersion != old.pinVersion;
            if (!versionChanged) {
              pinHash = old.pinHash;
              if (pinVersion.isEmpty) pinVersion = old.pinVersion;
            }
          }
        }
        if (pinHash.isEmpty) continue;
        entries.add(
          CachedStaffPin(
            userId: member.userId,
            email: member.email,
            fullName: member.fullName,
            role: member.role,
            pinHash: pinHash,
            pinVersion: pinVersion,
          ),
        );
      }
      if (entries.isEmpty) {
        await _authStore.clearStaffPinCache();
      } else {
        await _authStore.saveStaffPinCache(
          StaffPinCache(tenantId: tenantId, staff: entries),
        );
      }
      // Update per-staff offline credentials: drop removed staff and sync
      // roles changed on the server.
      final currentRoles = <String, UserRole>{
        for (final member in staff) member.userId: member.role,
      };
      await _authStore.removeStaffCredentialsExcept(
        tenantId: tenantId,
        userIds: currentRoles.keys.toSet(),
        roles: currentRoles,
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
    for (var i = 0; i < cache.staff.length; i++) {
      final entry = cache.staff[i];
      if (!pinMatchesHash(pin, entry.pinHash)) continue;
      // Upgrade old single SHA-256 hashes to salted PBKDF2 after a match.
      if (!isCurrentPinHash(entry.pinHash)) {
        final upgraded = List<CachedStaffPin>.from(cache.staff);
        upgraded[i] = CachedStaffPin(
          userId: entry.userId,
          email: entry.email,
          fullName: entry.fullName,
          role: entry.role,
          pinHash: hashPin(pin),
          pinVersion: entry.pinVersion,
        );
        await _authStore.saveStaffPinCache(
          StaffPinCache(tenantId: cache.tenantId, staff: upgraded),
        );
      }
      return entry;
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
