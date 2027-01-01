import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/local/app_database.dart';
import '../../data/local/demo_seed_data.dart';
import '../../data/local/session_preferences.dart';
import '../../domain/entities/account_entities.dart';
import '../../domain/entities/audit_entities.dart';
import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/shop_entities.dart';
import '../../domain/errors/pos_failure.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../domain/utils/server_url_policy.dart';
import '../../domain/utils/uuid_generator.dart';
import 'cart_provider.dart';
import 'catalog_provider.dart';
import 'credit_provider.dart';
import 'di_providers.dart';
import 'inventory_provider.dart';
import 'purchase_provider.dart';
import 'mmqr_profile_provider.dart';
import 'receipt_profile_provider.dart';
import 'sales_provider.dart';
import 'shift_provider.dart';

class AuthState {
  const AuthState({
    this.useLiveServer = true,
    this.isDemoMode = false,
    this.serverUrl = SessionPreferences.defaultBaseUrl,
    this.isBootstrapping = false,
    this.isLoading = false,
    this.errorMessage,
    this.session,
    this.taxMode = TaxMode.none,
    this.taxRatePercent = 0,
    this.license,
    this.accountStatus = AccountAccessStatus.unknown,
    this.accountLastVerifiedAt,
    this.isUsingOfflineLicense = false,
    this.legacyDataPending,
    this.legacyConfirmRequest,
    this.accessNotice,
    this.accessWarning,
    this.accessWarningStatus,
    this.accessWarningUntil,
  });

  final bool useLiveServer;

  /// True when the app is running in the offline Demo mode.
  final bool isDemoMode;
  final String serverUrl;
  final bool isBootstrapping;
  final bool isLoading;
  final String? errorMessage;
  final UserSession? session;
  final TaxMode taxMode;
  final double taxRatePercent;

  /// Shop license controlled by Platform Admin.
  final ShopLicense? license;

  /// Result of the last account validity check (server or offline grace).
  final AccountAccessStatus accountStatus;

  /// Last time the server confirmed the account is active.
  final DateTime? accountLastVerifiedAt;
  final bool isUsingOfflineLicense;

  /// Old device data that was not copied because its owner could not be
  /// verified for the signed-in shop.
  final LegacyDatabaseReport? legacyDataPending;

  /// Old device data waiting for the owner's explicit confirmation before it
  /// is copied to this account. POS stays closed while this is not null.
  final LegacyDatabaseReport? legacyConfirmRequest;

  /// Message shown on the login screen after POS access was closed (for
  /// example: internet needed, or the license was suspended).
  final String? accessNotice;

  /// Warning shown over the POS right before the app closes POS and returns
  /// to the login screen. It is null when no warning is active.
  final String? accessWarning;
  final AccountAccessStatus? accessWarningStatus;
  final DateTime? accessWarningUntil;

  bool get isAuthenticated => session != null;

  /// True only when the session exists, no owner confirmation is pending and
  /// the server license allows use.
  bool get hasPosAccess =>
      session != null && legacyConfirmRequest == null && canMakeSale;

  bool get canMakeSale {
    if (isDemoMode) return session != null;
    final current = license;
    if (!accountStatus.canMakeSale || current == null) return false;
    final now = DateTime.now();
    return isUsingOfflineLicense
        ? current.canUseOfflineAt(now)
        : current.isUsableAt(now);
  }

  String get accountStatusMessage => accountAccessMessage(accountStatus);

  AuthState copyWith({
    bool? useLiveServer,
    bool? isDemoMode,
    String? serverUrl,
    bool? isBootstrapping,
    bool? isLoading,
    Object? errorMessage = _sentinel,
    Object? session = _sentinel,
    TaxMode? taxMode,
    double? taxRatePercent,
    Object? license = _sentinel,
    AccountAccessStatus? accountStatus,
    Object? accountLastVerifiedAt = _sentinel,
    bool? isUsingOfflineLicense,
    Object? legacyDataPending = _sentinel,
    Object? legacyConfirmRequest = _sentinel,
    Object? accessNotice = _sentinel,
    Object? accessWarning = _sentinel,
    Object? accessWarningStatus = _sentinel,
    Object? accessWarningUntil = _sentinel,
  }) {
    return AuthState(
      useLiveServer: useLiveServer ?? this.useLiveServer,
      isDemoMode: isDemoMode ?? this.isDemoMode,
      serverUrl: serverUrl ?? this.serverUrl,
      isBootstrapping: isBootstrapping ?? this.isBootstrapping,
      isLoading: isLoading ?? this.isLoading,
      errorMessage: identical(errorMessage, _sentinel)
          ? this.errorMessage
          : errorMessage as String?,
      session: identical(session, _sentinel)
          ? this.session
          : session as UserSession?,
      taxMode: taxMode ?? this.taxMode,
      taxRatePercent: taxRatePercent ?? this.taxRatePercent,
      license: identical(license, _sentinel)
          ? this.license
          : license as ShopLicense?,
      accountStatus: accountStatus ?? this.accountStatus,
      accountLastVerifiedAt: identical(accountLastVerifiedAt, _sentinel)
          ? this.accountLastVerifiedAt
          : accountLastVerifiedAt as DateTime?,
      isUsingOfflineLicense:
          isUsingOfflineLicense ?? this.isUsingOfflineLicense,
      legacyDataPending: identical(legacyDataPending, _sentinel)
          ? this.legacyDataPending
          : legacyDataPending as LegacyDatabaseReport?,
      legacyConfirmRequest: identical(legacyConfirmRequest, _sentinel)
          ? this.legacyConfirmRequest
          : legacyConfirmRequest as LegacyDatabaseReport?,
      accessNotice: identical(accessNotice, _sentinel)
          ? this.accessNotice
          : accessNotice as String?,
      accessWarning: identical(accessWarning, _sentinel)
          ? this.accessWarning
          : accessWarning as String?,
      accessWarningStatus: identical(accessWarningStatus, _sentinel)
          ? this.accessWarningStatus
          : accessWarningStatus as AccountAccessStatus?,
      accessWarningUntil: identical(accessWarningUntil, _sentinel)
          ? this.accessWarningUntil
          : accessWarningUntil as DateTime?,
    );
  }
}

String accountAccessMessage(AccountAccessStatus status) {
  switch (status) {
    case AccountAccessStatus.blocked:
      return 'ဆိုင်အကောင့် သို့မဟုတ် License ကို ပိတ်ထားသဖြင့် POS ကို ဖွင့်မထားပါ။ Platform Admin ကို ဆက်သွယ်ပါ။';
    case AccountAccessStatus.graceExpired:
      return 'Internet လိုသည်။ အော့ဖ်လိုင်း အသုံးပြုခွင့် ကုန်ဆုံးသွားပါပြီ။ အင်တာနက်ချိတ်ဆက်ပြီး ပြန်လည်ဝင်ရောက်ပါ။';
    case AccountAccessStatus.unknown:
      return 'အကောင့် အခြေအနေ မစစ်ဆေးရသေးပါ။';
    case AccountAccessStatus.active:
      return 'အကောင့် အသုံးပြုနိုင်ပါသည်။';
  }
}

const Object _sentinel = Object();

final authNotifierProvider = NotifierProvider<AuthNotifier, AuthState>(
  AuthNotifier.new,
);

/// Manages authentication session, server connection settings, and tax configuration.
class AuthNotifier extends Notifier<AuthState> {
  /// How long the warning stays on screen before POS closes.
  static const accessWarningDuration = Duration(seconds: 60);

  Timer? _licenseTimer;
  bool _accountCheckInFlight = false;
  String? _loadedPosTenantId;
  Completer<bool>? _legacyConfirmCompleter;

  @override
  AuthState build() {
    ref.onDispose(_stopLicenseTimer);
    return const AuthState();
  }

  void _stopLicenseTimer() {
    _licenseTimer?.cancel();
    _licenseTimer = null;
  }

  /// Re-checks the license/account periodically while the app stays open.
  void _startLicenseTimer() {
    if (_licenseTimer != null) return;
    final interval = ref.read(licenseCheckIntervalProvider);
    if (interval == null) return;
    _licenseTimer = Timer.periodic(interval, (_) {
      if (state.session == null) {
        _stopLicenseTimer();
        return;
      }
      unawaited(checkAccountValidity());
    });
  }

  AuthRepository get _authRepo => ref.read(authRepositoryProvider);

  Future<void> initialize() async {
    state = state.copyWith(isBootstrapping: true);
    try {
      final config = await ref
          .read(settingsRepositoryProvider)
          .loadConnectionConfig();
      final urlInvalid =
          config.useLiveServer && validateServerUrl(config.baseUrl) != null;
      final safeUrl = urlInvalid
          ? SessionPreferences.defaultBaseUrl
          : config.baseUrl;
      if (urlInvalid) {
        await ref
            .read(settingsRepositoryProvider)
            .saveConnectionModeAndUrl(
              useLiveServer: config.useLiveServer,
              baseUrl: safeUrl,
            );
      }
      state = state.copyWith(
        useLiveServer: config.useLiveServer,
        serverUrl: safeUrl,
        taxMode: config.taxMode,
        taxRatePercent: config.taxRatePercent,
      );

      // Resume an active Demo session without contacting the server.
      final savedAuth = await ref.read(authLocalStoreProvider).loadSession();
      if (savedAuth != null && savedAuth.token == demoSessionToken) {
        final cached = await ref
            .read(authLocalStoreProvider)
            .loadUserSession();
        if (cached != null) {
          await _activateDemoSession(cached);
          return;
        }
      }

      if (await _authRepo.hasSavedSession()) {
        try {
          final restored = await ref
              .read(restoreSessionUseCaseProvider)
              .execute();
          await _activateSession(restored);
        } on PosException catch (e) {
          final isLicenseBlock =
              e.code == 'LICENSE_EXPIRED' ||
              e.code == 'TENANT_SUSPENDED' ||
              e.code == 'SUBSCRIPTION_INACTIVE';
          final cached = isLicenseBlock
              ? await ref.read(authLocalStoreProvider).loadUserSession()
              : null;
          if (cached != null) {
            ref.read(activeTenantIdProvider.notifier).setTenant(cached.shop.id);
            ref
                .read(activeShopNameProvider.notifier)
                .setShopName(cached.shop.name);
            state = state.copyWith(
              session: cached,
              accountStatus: AccountAccessStatus.blocked,
            );
          } else {
            await _authRepo.logout();
            state = state.copyWith(session: null, license: null);
          }
        } catch (_) {
          await _authRepo.logout();
          state = state.copyWith(session: null, license: null);
        }
      }
    } finally {
      state = state.copyWith(isBootstrapping: false);
    }
  }

  /// Saves connection mode and server URL. Returns `false` and sets
  /// [AuthState.errorMessage] when the URL is not allowed (for example plain
  /// HTTP in a release build).
  Future<bool> configureConnection({
    required bool useLiveServer,
    required String serverUrl,
  }) async {
    final trimmed = serverUrl.trim();
    final normalized = trimmed.isEmpty
        ? SessionPreferences.defaultBaseUrl
        : trimmed;
    if (useLiveServer) {
      final urlError = validateServerUrl(normalized);
      if (urlError != null) {
        state = state.copyWith(errorMessage: urlError);
        return false;
      }
    }
    await ref
        .read(settingsRepositoryProvider)
        .saveConnectionModeAndUrl(
          useLiveServer: useLiveServer,
          baseUrl: normalized,
        );
    state = state.copyWith(
      useLiveServer: useLiveServer,
      serverUrl: normalized,
      errorMessage: null,
    );
    return true;
  }

  Future<void> configureTax({
    required TaxMode taxMode,
    required double taxRatePercent,
  }) async {
    final safeRate = taxRatePercent.clamp(0.0, 100.0);
    await ref
        .read(settingsRepositoryProvider)
        .saveTaxSettings(taxMode: taxMode, taxRatePercent: safeRate);
    state = state.copyWith(taxMode: taxMode, taxRatePercent: safeRate);
  }

  /// Token saved for the offline Demo mode session.
  static const String demoSessionToken = 'DEMO-LOCAL';

  /// Enters offline Demo mode with sample products. No login or internet is
  /// needed, and live accounts are not touched.
  Future<bool> startDemoMode() async {
    if (state.isLoading) return false;
    state = state.copyWith(
      isLoading: true,
      errorMessage: null,
      accessNotice: null,
    );
    try {
      await ref
          .read(settingsRepositoryProvider)
          .saveConnectionModeAndUrl(
            useLiveServer: false,
            baseUrl: state.serverUrl,
          );
      final session = UserSession(
        userId: 'demo-owner',
        email: 'demo@cornershop.local',
        fullName: 'ဆိုင်ပိုင်ရှင် (Demo)',
        role: UserRole.owner,
        token: demoSessionToken,
        shop: const ShopInfo(
          id: 'demo-local-shop',
          name: 'Corner Shop နမူနာဆိုင်',
          slug: 'demo-local-shop',
          currencyCode: 'MMK',
          phone: '09-000000000',
          address: 'နမူနာလိပ်စာ - Demo ဆိုင်',
        ),
        counter: const CounterInfo(
          id: 'demo-counter-main',
          code: 'MAIN',
          name: 'ကောင်တာ 1',
        ),
      );
      final authStore = ref.read(authLocalStoreProvider);
      await authStore.saveSession(
        token: demoSessionToken,
        tenantId: session.shop.id,
        counterId: session.counter.id,
      );
      await authStore.saveUserSession(session);
      await _activateDemoSession(session);
      return true;
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'Demo စမ်းသုံး၍ မရပါ။ ထပ်ကြိုးစားပါ။',
      );
      return false;
    }
  }

  Future<void> _activateDemoSession(UserSession session) async {
    ref.read(activeTenantIdProvider.notifier).setTenant(session.shop.id);
    ref.read(activeShopNameProvider.notifier).setShopName(session.shop.name);

    // Seed sample products once into the demo shop's own local database.
    await DemoSeedData.seedIfEmpty(ref.read(posLocalDataSourceProvider));

    await Future.wait([
      ref.read(catalogNotifierProvider.notifier).loadInitial(session),
      ref
          .read(salesNotifierProvider.notifier)
          .refreshSalesHistory(session: session),
      ref
          .read(creditNotifierProvider.notifier)
          .refreshCreditState(session: session),
      ref
          .read(purchaseNotifierProvider.notifier)
          .refreshPurchases(session: session),
    ]);

    // Open a demo shift automatically so the shop can sell right away.
    try {
      final shiftRepo = ref.read(shiftRepositoryProvider);
      final openShift = await shiftRepo.getOpenShift(
        counterId: session.counter.id,
      );
      if (openShift == null) {
        await shiftRepo.openShift(
          session: session,
          openingCash: 50000,
          note: 'Demo စမ်းသုံးရန် အ​ဖွင့်ငွေ',
        );
      }
    } catch (_) {
      // Shift can still be opened manually from the Shift tab.
    }
    await ref.read(shiftNotifierProvider.notifier).refreshShiftState(
      session: session,
    );

    ref.read(cartNotifierProvider.notifier).reset();
    await ref.read(cartNotifierProvider.notifier).loadHeldBills();
    ref.read(inventoryNotifierProvider.notifier).reset();
    await ref
        .read(inventoryNotifierProvider.notifier)
        .refreshLowStockAlerts(session: session);
    await ref.read(receiptProfileProvider.notifier).load(session);
    await ref.read(mmqrProfileProvider.notifier).load(session);

    state = state.copyWith(
      session: session,
      isDemoMode: true,
      useLiveServer: false,
      isLoading: false,
      errorMessage: null,
      accessNotice: null,
      license: null,
      accountStatus: AccountAccessStatus.active,
      accountLastVerifiedAt: null,
      isUsingOfflineLicense: false,
      legacyDataPending: null,
      legacyConfirmRequest: null,
      accessWarning: null,
      accessWarningStatus: null,
      accessWarningUntil: null,
    );
  }

  void clearError() {
    if (state.errorMessage != null) {
      state = state.copyWith(errorMessage: null);
    }
  }

  Future<bool> login({required String email, required String password}) async {
    state = state.copyWith(
      isLoading: true,
      errorMessage: null,
      accessNotice: null,
    );
    try {
      final session = await ref
          .read(loginUseCaseProvider)
          .execute(email: email, password: password);
      await _activateSession(session);
      return state.session != null;
    } on PosException catch (e) {
      state = state.copyWith(
        session: null,
        isLoading: false,
        errorMessage: e.message,
      );
      return false;
    } catch (_) {
      state = state.copyWith(
        session: null,
        isLoading: false,
        errorMessage: 'ဝင်ရောက်မှု မအောင်မြင်ပါ။ ထပ်မံကြိုးစားကြည့်ပါ။',
      );
      return false;
    }
  }

  Future<bool> switchStaffByPin(String pin) async {
    final previous = state.session;
    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final nextSession = await _authRepo.loginWithPin(
        pin: pin,
        currentSession: previous,
      );
      if (previous == null) {
        final ok = await _activateSession(nextSession);
        if (!ok) return false;
      } else {
        ref.read(inventoryNotifierProvider.notifier).lockProfitView();
        state = state.copyWith(
          session: nextSession,
          isLoading: false,
          errorMessage: null,
        );
      }
      await ref
          .read(auditRepositoryProvider)
          .recordAuditLog(
            AuditLogEntry(
              id: UuidGenerator.v7(),
              action: AuditActionType.staffPinSwitch,
              actorUserId: nextSession.userId,
              actorName: nextSession.fullName,
              actorRole: nextSession.role,
              targetId: nextSession.email,
              details: previous == null
                  ? 'PIN ဖြင့် ${nextSession.fullName} (${nextSession.role.label}) ဝင်ရောက်ခဲ့သည်'
                  : '${previous.fullName} မှ ${nextSession.fullName} (${nextSession.role.label}) သို့ PIN ဖြင့် ပြောင်းဝင်ခဲ့သည်',
              createdAt: DateTime.now(),
            ),
          );
      return true;
    } on PosException catch (e) {
      state = state.copyWith(isLoading: false, errorMessage: e.message);
      return false;
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'PIN ဖြင့် ဝင်ရောက်၍ မရပါ။',
      );
      return false;
    }
  }

  /// Answers the owner confirmation for old device data.
  Future<void> resolveLegacyConfirm(bool allow) async {
    final completer = _legacyConfirmCompleter;
    _legacyConfirmCompleter = null;
    if (state.legacyConfirmRequest != null) {
      state = state.copyWith(legacyConfirmRequest: null);
    }
    if (completer != null && !completer.isCompleted) {
      completer.complete(allow);
    }
  }

  /// Shows the owner confirmation and waits for the answer.
  Future<bool> _askLegacyOwnerConfirm(LegacyDatabaseReport report) async {
    final completer = Completer<bool>();
    _legacyConfirmCompleter = completer;
    state = state.copyWith(legacyConfirmRequest: report);
    return completer.future;
  }

  Future<StaffMember> verifyManagerPin(String pin) {
    return _authRepo.verifyManagerPin(pin: pin);
  }

  Future<List<StaffMember>> getStaffDirectory() {
    return _authRepo.getStaffDirectory();
  }

  Future<bool> _activateSession(UserSession session) async {
    // Keep the new session in state so the license check can run for it.
    // POS is not shown while the status is still unknown.
    _loadedPosTenantId = null;
    state = state.copyWith(
      session: session,
      isDemoMode: false,
      license: null,
      accountStatus: AccountAccessStatus.unknown,
      accountLastVerifiedAt: null,
      isUsingOfflineLicense: false,
      errorMessage: null,
      accessNotice: null,
    );

    // Fetch the license right after login. POS opens only when the server
    // says the shop can use the app (canUseApp = true).
    // Keep the session & tenant when blocked/expired so _AccessBlockedScreen
    // can let the user retry after renewal or back up their local data.
    final status = await _checkAccountValidity(
      session,
      logoutOnFailure: false,
    );
    if (status != AccountAccessStatus.active) {
      if (state.session != null) {
        ref.read(activeTenantIdProvider.notifier).setTenant(session.shop.id);
        ref
            .read(activeShopNameProvider.notifier)
            .setShopName(session.shop.name);
      }
      state = state.copyWith(isLoading: false);
      return false;
    }

    await _loadTenantPosData(session);
    return true;
  }

  Future<void> _loadTenantPosData(UserSession session) async {
    // Copy old single-account data to this shop only when ownership is proven.
    // Shop name alone is not enough because two owners can share a shop name.
    LegacyDatabaseReport? legacyPending;
    if (ref.read(enablePersistenceProvider)) {
      final existingLegacy = await LegacyDatabaseMigrator.inspect();
      if (existingLegacy != null) {
        final allowedUserIds = <String>{session.userId};
        try {
          final staff = await _authRepo.getStaffDirectory();
          for (final member in staff) {
            if (member.userId.trim().isNotEmpty) {
              allowedUserIds.add(member.userId.trim());
            }
          }
        } catch (_) {
          // Offline or server error: only the signed-in user id is known.
        }
        var outcome = await LegacyDatabaseMigrator.migrateForSession(
          tenantId: session.shop.id,
          shopName: session.shop.name,
          allowedUserIds: allowedUserIds,
        );
        if (outcome == LegacyMigrationOutcome.needsOwnerConfirmation) {
          final report = await LegacyDatabaseMigrator.inspect();
          if (report != null && report.belongsToShop(session.shop.name)) {
            final confirmed = await _askLegacyOwnerConfirm(report);
            if (confirmed) {
              outcome = await LegacyDatabaseMigrator.migrateForSession(
                tenantId: session.shop.id,
                shopName: session.shop.name,
                allowedUserIds: allowedUserIds,
                confirmOwner: true,
              );
            } else {
              legacyPending = report;
            }
          }
        }
        if (outcome == LegacyMigrationOutcome.unverified) {
          legacyPending = await LegacyDatabaseMigrator.inspect();
        }
      }
    }
    // Switch to this shop's own local database before loading any POS data.
    ref.read(activeTenantIdProvider.notifier).setTenant(session.shop.id);
    ref.read(activeShopNameProvider.notifier).setShopName(session.shop.name);
    ref.read(cartNotifierProvider.notifier).reset();
    ref.read(inventoryNotifierProvider.notifier).reset();
    await Future.wait([
      ref.read(catalogNotifierProvider.notifier).loadInitial(session),
      ref
          .read(salesNotifierProvider.notifier)
          .refreshSalesHistory(session: session),
      ref
          .read(shiftNotifierProvider.notifier)
          .refreshShiftState(session: session),
      ref
          .read(creditNotifierProvider.notifier)
          .refreshCreditState(session: session),
      ref
          .read(purchaseNotifierProvider.notifier)
          .refreshPurchases(session: session),
      ref.read(cartNotifierProvider.notifier).loadHeldBills(),
      ref
          .read(inventoryNotifierProvider.notifier)
          .refreshLowStockAlerts(session: session),
      ref.read(receiptProfileProvider.notifier).load(session),
      ref.read(mmqrProfileProvider.notifier).load(session),
    ]);

    _loadedPosTenantId = session.shop.id;
    state = state.copyWith(
      session: session,
      isLoading: false,
      errorMessage: null,
      legacyDataPending: legacyPending,
    );
    _startLicenseTimer();
    if (state.useLiveServer && ref.read(serverPosSyncEnabledProvider)) {
      Future.microtask(
        () => ref
            .read(salesNotifierProvider.notifier)
            .probeConnectivityAndAutoSync(),
      );
    }
  }

  /// Checks account validity with Platform Admin.
  ///
  /// Policy:
  /// - Online: verify with the server and update the last verified time.
  /// - Offline: keep POS open only within [ShopLicense.offlineGracePeriod]
  ///   (7 days) after the last server verification and while the cached
  ///   license is in its 7-day offline grace period after expiry.
  /// - Server confirms the account is blocked or the license cannot be used:
  ///   close POS, delete the saved token and show the login screen.
  /// - Offline limit passed: close POS, delete the saved token and show the
  ///   login screen with an "Internet လိုသည်" notice.
  /// Existing local POS data is never deleted.
  Future<AccountAccessStatus> checkAccountValidity() async {
    final session = state.session;
    if (session == null) return state.accountStatus;
    if (_accountCheckInFlight) return state.accountStatus;
    _accountCheckInFlight = true;
    try {
      return await _checkAccountValidity(session);
    } finally {
      _accountCheckInFlight = false;
    }
  }

  /// Re-checks the account/license from the blocked/expired screen. Unlike
  /// [checkAccountValidity], a failed check keeps the session so the user can
  /// still retry, make a backup or log out.
  Future<AccountAccessStatus> retryAccountCheck() async {
    final session = state.session;
    if (session == null) return state.accountStatus;
    if (_accountCheckInFlight) return state.accountStatus;
    _accountCheckInFlight = true;
    try {
      final status = await _checkAccountValidity(
        session,
        logoutOnFailure: false,
      );
      if (status == AccountAccessStatus.active &&
          _loadedPosTenantId != session.shop.id) {
        await _loadTenantPosData(session);
      }
      return status;
    } finally {
      _accountCheckInFlight = false;
    }
  }

  Future<void> _denyAccess(
    String notice,
    AccountAccessStatus status, {
    required bool logoutOnFailure,
    bool warnFirst = false,
  }) async {
    if (logoutOnFailure) {
      await _forceLoginWithNotice(notice, status, warnFirst: warnFirst);
      return;
    }
    state = state.copyWith(
      accountStatus: status,
      accessWarning: null,
      accessWarningStatus: null,
      accessWarningUntil: null,
    );
  }

  Future<AccountAccessStatus> _checkAccountValidity(
    UserSession session, {
    bool logoutOnFailure = true,
  }) async {
    final repo = ref.read(platformAccountRepositoryProvider);

    bool sameSession() {
      final current = state.session;
      return current != null &&
          current.token == session.token &&
          current.shop.id == session.shop.id &&
          current.userId == session.userId;
    }

    // 1. Online check with the server. Both the account and the license must
    // come from the server before the last verified time is updated.
    try {
      final fetched = await Future.wait([
        repo.fetchAccount(
          token: session.token,
          tenantId: session.shop.id,
        ),
        repo.fetchLicense(
          token: session.token,
          tenantId: session.shop.id,
        ),
      ]);
      final account = fetched[0] as PlatformAccount;
      final license = fetched[1] as ShopLicense;
      if (!sameSession()) return state.accountStatus;
      final now = DateTime.now();
      if (!account.isActive || !license.isUsableAt(now)) {
        await _denyAccess(
          accountAccessMessage(AccountAccessStatus.blocked),
          AccountAccessStatus.blocked,
          logoutOnFailure: logoutOnFailure,
          warnFirst: state.hasPosAccess,
        );
        return AccountAccessStatus.blocked;
      }
      await repo.saveLastVerifiedAt(now);
      state = state.copyWith(
        license: license,
        accountStatus: AccountAccessStatus.active,
        accountLastVerifiedAt: now,
        isUsingOfflineLicense: false,
        accessWarning: null,
        accessWarningStatus: null,
        accessWarningUntil: null,
      );
      return AccountAccessStatus.active;
    } on PosException catch (e) {
      if (!sameSession()) return state.accountStatus;
      if (e.code != 'NETWORK_ERROR') {
        // TENANT_SUSPENDED, SUBSCRIPTION_INACTIVE, LICENSE_EXPIRED,
        // UNAUTHORIZED and any other server denial close POS access.
        final mustLogout = e.code == 'UNAUTHORIZED';
        await _denyAccess(
          mustLogout
              ? 'အကောင့်ဝင်ရောက်မှု သက်တမ်းကုန်သွားပါပြီ။ ပြန်လည်ဝင်ရောက်ပါ။'
              : accountAccessMessage(AccountAccessStatus.blocked),
          AccountAccessStatus.blocked,
          logoutOnFailure: logoutOnFailure && mustLogout,
          warnFirst: state.hasPosAccess,
        );
        return AccountAccessStatus.blocked;
      }
      // Only a connection failure may use the offline grace policy.
    } catch (_) {
      if (!sameSession()) return state.accountStatus;
      await _denyAccess(
        accountAccessMessage(AccountAccessStatus.blocked),
        AccountAccessStatus.blocked,
        logoutOnFailure: logoutOnFailure,
        warnFirst: state.hasPosAccess,
      );
      return AccountAccessStatus.blocked;
    }

    // 2. Offline: use cached account/license and the last verified time.
    if (!sameSession()) return state.accountStatus;
    final lastVerified =
        await repo.getLastVerifiedAt() ?? state.accountLastVerifiedAt;
    final cachedAccount = await repo.getCachedAccount();
    final cachedLicense = await repo.getCachedLicense();
    final now = DateTime.now();
    final withinOfflineLimit =
        lastVerified != null &&
        !lastVerified.isAfter(now) &&
        now.difference(lastVerified) <= ShopLicense.offlineGracePeriod;
    final cachedAllowed =
        withinOfflineLimit &&
        cachedAccount != null &&
        cachedAccount.isActive &&
        cachedAccount.userId == session.userId &&
        cachedLicense != null &&
        cachedLicense.tenantId == session.shop.id &&
        cachedLicense.canUseOfflineAt(now);
    if (!cachedAllowed) {
      await _denyAccess(
        accountAccessMessage(AccountAccessStatus.graceExpired),
        AccountAccessStatus.graceExpired,
        logoutOnFailure: logoutOnFailure,
        warnFirst: state.hasPosAccess,
      );
      return AccountAccessStatus.graceExpired;
    }
    state = state.copyWith(
      license: cachedLicense,
      accountStatus: AccountAccessStatus.active,
      accountLastVerifiedAt: lastVerified,
      isUsingOfflineLicense: true,
    );
    return AccountAccessStatus.active;
  }

  /// Closes POS, deletes the saved token and returns to the login screen
  /// with [notice]. Local POS data is not touched.
  ///
  /// When [warnFirst] is true and POS is open, a warning is shown first for
  /// [accessWarningDuration]. POS closes after the warning countdown ends or
  /// when the user taps the close button.
  Future<void> _forceLoginWithNotice(
    String notice,
    AccountAccessStatus status, {
    bool warnFirst = false,
  }) async {
    if (warnFirst && state.session != null) {
      // Keep the same deadline when the warning is already on screen.
      if (state.accessWarning != null) return;
      state = state.copyWith(
        accessWarning: notice,
        accessWarningStatus: status,
        accessWarningUntil: DateTime.now().add(accessWarningDuration),
      );
      return;
    }
    _stopLicenseTimer();
    _loadedPosTenantId = null;
    await _authRepo.logout();
    ref.read(catalogNotifierProvider.notifier).reset();
    ref.read(cartNotifierProvider.notifier).reset();
    ref.read(salesNotifierProvider.notifier).reset();
    ref.read(inventoryNotifierProvider.notifier).reset();
    ref.read(shiftNotifierProvider.notifier).reset();
    ref.read(creditNotifierProvider.notifier).reset();
    ref.read(purchaseNotifierProvider.notifier).reset();
    ref.read(receiptProfileProvider.notifier).reset();
    ref.read(mmqrProfileProvider.notifier).reset();
    ref.read(activeTenantIdProvider.notifier).setTenant(null);
    ref.read(activeShopNameProvider.notifier).setShopName(null);
    state = AuthState(
      useLiveServer: state.useLiveServer,
      serverUrl: state.serverUrl,
      taxMode: state.taxMode,
      taxRatePercent: state.taxRatePercent,
      accountStatus: status,
      accessNotice: notice,
    );
  }

  /// Runs after the access warning countdown ends or the user taps close.
  Future<void> confirmAccessClose() async {
    final notice = state.accessWarning;
    if (notice == null) return;
    final status = state.accessWarningStatus ?? AccountAccessStatus.graceExpired;
    // Keep the session & tenant for license/grace blocks so _AccessBlockedScreen
    // lets the user back up local data or retry after renewal.
    if (state.session != null &&
        (status == AccountAccessStatus.blocked ||
            status == AccountAccessStatus.graceExpired)) {
      state = state.copyWith(
        accountStatus: status,
        accessWarning: null,
        accessWarningStatus: null,
        accessWarningUntil: null,
      );
      return;
    }
    await _forceLoginWithNotice(notice, status);
  }

  Future<void> logout() async {
    _stopLicenseTimer();
    _loadedPosTenantId = null;
    await _authRepo.logout();
    ref.read(catalogNotifierProvider.notifier).reset();
    ref.read(cartNotifierProvider.notifier).reset();
    ref.read(salesNotifierProvider.notifier).reset();
    ref.read(inventoryNotifierProvider.notifier).reset();
    ref.read(shiftNotifierProvider.notifier).reset();
    ref.read(creditNotifierProvider.notifier).reset();
    ref.read(purchaseNotifierProvider.notifier).reset();
    ref.read(receiptProfileProvider.notifier).reset();
    ref.read(mmqrProfileProvider.notifier).reset();
    ref.read(activeTenantIdProvider.notifier).setTenant(null);
    ref.read(activeShopNameProvider.notifier).setShopName(null);
    state = AuthState(
      useLiveServer: state.useLiveServer,
      serverUrl: state.serverUrl,
      taxMode: state.taxMode,
      taxRatePercent: state.taxRatePercent,
    );
  }
}

/// Demo-mode local preview override for [StoreBusinessType].
/// In live server mode, [ShopLicense] from Platform Admin always controls this.
final demoBusinessTypeOverrideProvider =
    NotifierProvider<DemoBusinessTypeOverrideNotifier, StoreBusinessType?>(
      DemoBusinessTypeOverrideNotifier.new,
    );

class DemoBusinessTypeOverrideNotifier extends Notifier<StoreBusinessType?> {
  @override
  StoreBusinessType? build() => null;

  void setOverride(StoreBusinessType? type) {
    state = type;
  }
}

/// Active business vertical and feature flags for the signed-in shop.
/// Controlled by Platform Admin via GET /api/v1/auth/license.
final shopBusinessConfigProvider =
    Provider<({StoreBusinessType businessType, ShopFeatureFlags features})>((
      ref,
    ) {
      final auth = ref.watch(authNotifierProvider);
      final demoOverride = ref.watch(demoBusinessTypeOverrideProvider);
      if (!auth.useLiveServer && demoOverride != null) {
        return (
          businessType: demoOverride,
          features: ShopFeatureFlags.defaultsFor(demoOverride),
        );
      }
      final license = auth.license;
      if (license == null) {
        return (
          businessType: StoreBusinessType.general,
          features: ShopFeatureFlags.defaultsFor(StoreBusinessType.general),
        );
      }
      return (
        businessType: license.businessType,
        features: license.effectiveFeatures,
      );
    });
