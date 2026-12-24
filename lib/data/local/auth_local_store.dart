import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/entities/account_entities.dart';
import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/shop_entities.dart';

class AuthSessionData {
  const AuthSessionData({required this.token, this.tenantId, this.counterId});

  final String token;
  final String? tenantId;
  final String? counterId;
}

/// One staff member's cached PIN hash (used for offline PIN checks).
class CachedStaffPin {
  const CachedStaffPin({
    required this.userId,
    required this.email,
    required this.fullName,
    required this.role,
    required this.pinHash,
    this.pinVersion = '',
  });

  final String userId;
  final String email;
  final String fullName;
  final UserRole role;
  final String pinHash;

  /// Server PIN version (or PIN update time) that this hash came from.
  final String pinVersion;

  Map<String, dynamic> toJson() => {
    'userId': userId,
    'email': email,
    'fullName': fullName,
    'role': role.apiValue,
    'pinHash': pinHash,
    'pinVersion': pinVersion,
  };

  static CachedStaffPin? tryParse(Map<String, dynamic> json) {
    final pinHash = json['pinHash'] as String? ?? '';
    if (pinHash.isEmpty) return null;
    return CachedStaffPin(
      userId: json['userId'] as String? ?? '',
      email: json['email'] as String? ?? '',
      fullName: json['fullName'] as String? ?? '',
      role: UserRole.fromApi(json['role'] as String? ?? 'CASHIER'),
      pinHash: pinHash,
      pinVersion: json['pinVersion'] as String? ?? '',
    );
  }
}

/// Saved failed PIN attempt count and lockout time.
class PinAttemptState {
  const PinAttemptState({required this.failedAttempts, this.lockedUntil});

  final int failedAttempts;
  final DateTime? lockedUntil;
}

/// Cached staff PIN hashes for one shop.
class StaffPinCache {
  const StaffPinCache({required this.tenantId, required this.staff});

  final String tenantId;
  final List<CachedStaffPin> staff;
}

/// One staff member's own server token and role, saved from the last online
/// login. Offline PIN login uses this token, never another staff's token.
class CachedStaffCredential {
  const CachedStaffCredential({
    required this.userId,
    required this.token,
    required this.role,
  });

  final String userId;
  final String token;
  final UserRole role;

  Map<String, dynamic> toJson() => {
    'userId': userId,
    'token': token,
    'role': role.apiValue,
  };

  static CachedStaffCredential? tryParse(Map<String, dynamic> json) {
    final userId = json['userId'] as String? ?? '';
    final token = json['token'] as String? ?? '';
    if (userId.isEmpty || token.isEmpty) return null;
    return CachedStaffCredential(
      userId: userId,
      token: token,
      role: UserRole.fromApi(json['role'] as String? ?? 'CASHIER'),
    );
  }
}

/// Per-staff offline credentials for one shop.
class StaffCredentialCache {
  const StaffCredentialCache({required this.tenantId, required this.entries});

  final String tenantId;
  final List<CachedStaffCredential> entries;
}

/// Local storage for auth session and cached Platform Admin account/license.
/// Separate from POS data and from app settings in [SessionPreferences].
///
/// Token, session snapshot, cached account/license and the last verified time
/// are kept in encrypted platform storage (Keychain / Keystore), not in
/// SharedPreferences. Values saved by older versions in SharedPreferences are
/// moved to secure storage on first read.
class AuthLocalStore {
  AuthLocalStore({this.enabled = true, FlutterSecureStorage? secureStorage})
    : _secureStorage = secureStorage ?? const FlutterSecureStorage();

  final bool enabled;
  final FlutterSecureStorage _secureStorage;

  // Keep the existing key names so saved sessions survive the split.
  static const _keyToken = 'cs_auth_token';
  static const _keyTenantId = 'cs_tenant_id';
  static const _keyCounterId = 'cs_branch_id';
  static const _keyCachedAccount = 'cs_platform_account';
  static const _keyCachedLicense = 'cs_platform_license';
  static const _keyLastVerifiedAt = 'cs_platform_last_verified_at';
  static const _keyUserSession = 'cs_auth_user_session';
  static const _keyStaffPinCache = 'cs_staff_pin_cache';
  static const _keyStaffCredentialCache = 'cs_staff_credential_cache';
  static const _keyPinAttemptState = 'cs_pin_attempt_state';

  AuthSessionData? _memorySession;
  UserSession? _memoryUserSession;
  PlatformAccount? _memoryAccount;
  ShopLicense? _memoryLicense;
  DateTime? _memoryLastVerifiedAt;
  StaffPinCache? _memoryStaffPinCache;
  StaffCredentialCache? _memoryStaffCredentialCache;
  PinAttemptState? _memoryPinAttemptState;

  /// Loads the cached staff PIN hashes for offline PIN checks.
  Future<StaffPinCache?> loadStaffPinCache() async {
    if (!enabled) return _memoryStaffPinCache;
    final raw = await _readValue(_keyStaffPinCache);
    if (raw == null || raw.isEmpty) return null;
    try {
      final json = jsonDecode(raw);
      if (json is! Map<String, dynamic>) return null;
      final rows = (json['staff'] as List<dynamic>? ?? [])
          .cast<Map<String, dynamic>>();
      final staff = <CachedStaffPin>[];
      for (final row in rows) {
        final entry = CachedStaffPin.tryParse(row);
        if (entry != null && entry.pinHash.isNotEmpty) staff.add(entry);
      }
      return StaffPinCache(
        tenantId: json['tenantId'] as String? ?? '',
        staff: staff,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> saveStaffPinCache(StaffPinCache cache) async {
    _memoryStaffPinCache = cache;
    if (!enabled) return;
    await _writeValue(
      _keyStaffPinCache,
      jsonEncode({
        'tenantId': cache.tenantId,
        'staff': cache.staff.map((e) => e.toJson()).toList(),
      }),
    );
  }

  Future<void> clearStaffPinCache() async {
    _memoryStaffPinCache = null;
    if (!enabled) return;
    await _deleteValue(_keyStaffPinCache);
  }

  /// Loads the per-staff tokens and roles saved from online logins.
  Future<StaffCredentialCache?> loadStaffCredentialCache() async {
    if (!enabled) return _memoryStaffCredentialCache;
    final raw = await _readValue(_keyStaffCredentialCache);
    if (raw == null || raw.isEmpty) return null;
    try {
      final json = jsonDecode(raw);
      if (json is! Map<String, dynamic>) return null;
      final rows = (json['entries'] as List<dynamic>? ?? [])
          .cast<Map<String, dynamic>>();
      final entries = <CachedStaffCredential>[];
      for (final row in rows) {
        final entry = CachedStaffCredential.tryParse(row);
        if (entry != null) entries.add(entry);
      }
      return StaffCredentialCache(
        tenantId: json['tenantId'] as String? ?? '',
        entries: entries,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> saveStaffCredentialCache(StaffCredentialCache cache) async {
    _memoryStaffCredentialCache = cache;
    if (!enabled) return;
    await _writeValue(
      _keyStaffCredentialCache,
      jsonEncode({
        'tenantId': cache.tenantId,
        'entries': cache.entries.map((e) => e.toJson()).toList(),
      }),
    );
  }

  Future<void> clearStaffCredentialCache() async {
    _memoryStaffCredentialCache = null;
    if (!enabled) return;
    await _deleteValue(_keyStaffCredentialCache);
  }

  /// Keeps only credentials of [userIds] for [tenantId]. Other saved staff
  /// credentials (removed staff) are dropped. When [roles] is given, each kept
  /// credential gets the latest server role.
  Future<void> removeStaffCredentialsExcept({
    required String tenantId,
    required Set<String> userIds,
    Map<String, UserRole>? roles,
  }) async {
    final cache = await loadStaffCredentialCache();
    if (cache == null || cache.entries.isEmpty) return;
    if (cache.tenantId.isNotEmpty &&
        tenantId.isNotEmpty &&
        cache.tenantId != tenantId) {
      return;
    }
    final kept = <CachedStaffCredential>[
      for (final entry in cache.entries)
        if (userIds.contains(entry.userId))
          CachedStaffCredential(
            userId: entry.userId,
            token: entry.token,
            role: roles?[entry.userId] ?? entry.role,
          ),
    ];
    if (kept.isEmpty) {
      await clearStaffCredentialCache();
      return;
    }
    await saveStaffCredentialCache(
      StaffCredentialCache(tenantId: tenantId, entries: kept),
    );
  }

  Future<PinAttemptState?> loadPinAttemptState() async {
    if (!enabled) return _memoryPinAttemptState;
    final raw = await _readValue(_keyPinAttemptState);
    if (raw == null || raw.isEmpty) return null;
    try {
      final json = jsonDecode(raw);
      if (json is! Map<String, dynamic>) return null;
      final lockedRaw = json['lockedUntil'] as String?;
      return PinAttemptState(
        failedAttempts: (json['failedAttempts'] as num?)?.toInt() ?? 0,
        lockedUntil: lockedRaw == null ? null : DateTime.tryParse(lockedRaw),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> savePinAttemptState(PinAttemptState state) async {
    _memoryPinAttemptState = state;
    if (!enabled) return;
    await _writeValue(
      _keyPinAttemptState,
      jsonEncode({
        'failedAttempts': state.failedAttempts,
        'lockedUntil': state.lockedUntil?.toIso8601String(),
      }),
    );
  }

  Future<AuthSessionData?> loadSession() async {
    if (!enabled) return _memorySession;
    final token = await _readValue(_keyToken);
    if (token == null || token.isEmpty) return null;
    return AuthSessionData(
      token: token,
      tenantId: await _readValue(_keyTenantId),
      counterId: await _readValue(_keyCounterId),
    );
  }

  Future<void> saveSession({
    required String token,
    required String tenantId,
    String? counterId,
  }) async {
    _memorySession = AuthSessionData(
      token: token,
      tenantId: tenantId,
      counterId: counterId,
    );
    if (!enabled) return;
    await _writeValue(_keyToken, token);
    await _writeValue(_keyTenantId, tenantId);
    await _writeValue(_keyCounterId, counterId);
  }

  Future<void> clearSession() async {
    _memorySession = null;
    _memoryUserSession = null;
    if (!enabled) return;
    await _deleteValue(_keyToken);
    await _deleteValue(_keyTenantId);
    await _deleteValue(_keyCounterId);
    await _deleteValue(_keyUserSession);
  }

  /// Full session snapshot used when the app starts offline in live mode.
  Future<UserSession?> loadUserSession() async {
    if (!enabled) return _memoryUserSession;
    final raw = await _readValue(_keyUserSession);
    if (raw == null || raw.isEmpty) return null;
    try {
      final json = jsonDecode(raw);
      if (json is! Map<String, dynamic>) return null;
      final shop = json['shop'] as Map<String, dynamic>?;
      final counter = json['counter'] as Map<String, dynamic>?;
      if (shop == null || counter == null) return null;
      return UserSession(
        userId: json['userId'] as String? ?? '',
        email: json['email'] as String? ?? '',
        fullName: json['fullName'] as String? ?? '',
        role: UserRole.fromApi(json['role'] as String? ?? 'CASHIER'),
        token: json['token'] as String? ?? '',
        shop: ShopInfo(
          id: shop['id'] as String? ?? '',
          name: shop['name'] as String? ?? '',
          slug: shop['slug'] as String? ?? '',
          currencyCode: shop['currencyCode'] as String? ?? 'MMK',
          phone: shop['phone'] as String?,
          address: shop['address'] as String?,
        ),
        counter: CounterInfo(
          id: counter['id'] as String? ?? '',
          code: counter['code'] as String? ?? '',
          name: counter['name'] as String? ?? '',
          phone: counter['phone'] as String?,
          address: counter['address'] as String?,
          allowNegativeStock: counter['allowNegativeStock'] as bool? ?? false,
        ),
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> saveUserSession(UserSession session) async {
    _memoryUserSession = session;
    if (!enabled) return;
    await _writeValue(
      _keyUserSession,
      jsonEncode({
        'userId': session.userId,
        'email': session.email,
        'fullName': session.fullName,
        'role': session.role.apiValue,
        'token': session.token,
        'shop': {
          'id': session.shop.id,
          'name': session.shop.name,
          'slug': session.shop.slug,
          'currencyCode': session.shop.currencyCode,
          'phone': session.shop.phone,
          'address': session.shop.address,
        },
        'counter': {
          'id': session.counter.id,
          'code': session.counter.code,
          'name': session.counter.name,
          'phone': session.counter.phone,
          'address': session.counter.address,
          'allowNegativeStock': session.counter.allowNegativeStock,
        },
      }),
    );
  }

  Future<PlatformAccount?> loadCachedAccount() async {
    if (!enabled) return _memoryAccount;
    final raw = await _readValue(_keyCachedAccount);
    return _decode(raw, PlatformAccount.fromJson);
  }

  Future<void> saveCachedAccount(PlatformAccount? account) async {
    _memoryAccount = account;
    await _saveJson(_keyCachedAccount, account?.toJson());
  }

  Future<ShopLicense?> loadCachedLicense() async {
    if (!enabled) return _memoryLicense;
    final raw = await _readValue(_keyCachedLicense);
    return _decode(raw, ShopLicense.fromJson);
  }

  Future<void> saveCachedLicense(ShopLicense? license) async {
    _memoryLicense = license;
    await _saveJson(_keyCachedLicense, license?.toJson());
  }

  Future<DateTime?> loadLastVerifiedAt() async {
    if (!enabled) return _memoryLastVerifiedAt;
    final raw = await _readValue(_keyLastVerifiedAt);
    return raw == null ? null : DateTime.tryParse(raw);
  }

  Future<void> saveLastVerifiedAt(DateTime? verifiedAt) async {
    _memoryLastVerifiedAt = verifiedAt;
    if (!enabled) return;
    await _writeValue(_keyLastVerifiedAt, verifiedAt?.toIso8601String());
  }

  Future<void> clearPlatformCache() async {
    _memoryAccount = null;
    _memoryLicense = null;
    _memoryLastVerifiedAt = null;
    if (!enabled) return;
    await _deleteValue(_keyCachedAccount);
    await _deleteValue(_keyCachedLicense);
    await _deleteValue(_keyLastVerifiedAt);
  }

  T? _decode<T>(String? raw, T Function(Map<String, dynamic> json) parser) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) return parser(decoded);
    } catch (_) {
      // Ignore corrupted cache.
    }
    return null;
  }

  Future<void> _saveJson(String key, Map<String, dynamic>? value) async {
    if (!enabled) return;
    await _writeValue(key, value == null ? null : jsonEncode(value));
  }

  /// Reads a value from secure storage. If it is not there yet, moves a value
  /// left by an older version from SharedPreferences into secure storage.
  Future<String?> _readValue(String key) async {
    final secureValue = await _secureStorage.read(key: key);
    if (secureValue != null) return secureValue;

    final prefs = await SharedPreferences.getInstance();
    final legacy = prefs.getString(key);
    if (legacy == null) return null;
    await _secureStorage.write(key: key, value: legacy);
    await prefs.remove(key);
    return legacy;
  }

  Future<void> _writeValue(String key, String? value) async {
    if (value == null) {
      await _deleteValue(key);
      return;
    }
    await _secureStorage.write(key: key, value: value);
    // Remove any legacy plain copy so it does not stay in SharedPreferences.
    final prefs = await SharedPreferences.getInstance();
    if (prefs.containsKey(key)) {
      await prefs.remove(key);
    }
  }

  Future<void> _deleteValue(String key) async {
    await _secureStorage.delete(key: key);
    final prefs = await SharedPreferences.getInstance();
    if (prefs.containsKey(key)) {
      await prefs.remove(key);
    }
  }
}
