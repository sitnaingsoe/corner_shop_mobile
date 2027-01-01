import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/local/app_database.dart';
import 'domain/entities/account_entities.dart';
import 'presentation/l10n/app_language.dart';
import 'presentation/l10n/ui.dart';
import 'presentation/providers/auth_provider.dart';
import 'presentation/providers/di_providers.dart';
import 'presentation/screens/login_screen.dart';
import 'presentation/screens/pos_screen.dart';
import 'presentation/theme/app_theme_mode.dart';
import 'presentation/theme/pos_theme.dart';
import 'presentation/widgets/backup_restore_dialog.dart';

void main() {
  runApp(const ProviderScope(child: CornerShopPosApp()));
}

class CornerShopPosApp extends ConsumerStatefulWidget {
  const CornerShopPosApp({super.key});

  @override
  ConsumerState<CornerShopPosApp> createState() => _CornerShopPosAppState();
}

class _CornerShopPosAppState extends ConsumerState<CornerShopPosApp> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.read(appLanguageProvider.notifier).load();
      ref.read(appThemeModeProvider.notifier).load();
      ref.read(authNotifierProvider.notifier).initialize();
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(
      authNotifierProvider.select(
        (s) => (
          isBootstrapping: s.isBootstrapping,
          isLoading: s.isLoading,
          isAuthenticated: s.isAuthenticated,
          hasPosAccess: s.hasPosAccess,
          accountStatus: s.accountStatus,
          accessWarning: s.accessWarning,
          accessWarningUntil: s.accessWarningUntil,
          legacyConfirmRequest: s.legacyConfirmRequest,
        ),
      ),
    );

    final themeMode = ref.watch(appThemeModeProvider);

    return ValueListenableBuilder<AppLanguage>(
      valueListenable: appLanguageListenable,
      builder: (context, _, _) => MaterialApp(
      title: 'MyshopPos',
      debugShowCheckedModeBanner: false,
      theme: buildPosTheme(),
      darkTheme: buildPosDarkTheme(),
      themeMode: themeMode,
      home: Builder(
        builder: (_) {
          final isCheckingAccess =
              auth.isAuthenticated &&
              !auth.hasPosAccess &&
              (auth.isLoading ||
                  auth.accountStatus == AccountAccessStatus.unknown ||
                  auth.legacyConfirmRequest != null);
          final Widget content;
          if (auth.isBootstrapping) {
            content = const _BrandSplashScreen();
          } else if (!auth.isAuthenticated) {
            content = const LoginScreen();
          } else if (isCheckingAccess) {
            content = const Scaffold(
              key: Key('access_checking_screen'),
              body: Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircularProgressIndicator(),
                    SizedBox(height: 16),
                    Text('အကောင့်နှင့် လိုင်စင် စစ်ဆေးနေပါသည်...'),
                  ],
                ),
              ),
            );
          } else if (!auth.hasPosAccess) {
            // POS opens only after the server license allows use. Show clear
            // status and actions instead of an endless loading spinner.
            content = const _AccessBlockedScreen();
          } else {
            content = const PosScreen();
          }

          final overlays = <Widget>[
            if (auth.accessWarning != null)
              _AccessWarningOverlay(
                message: auth.accessWarning!,
                until: auth.accessWarningUntil ?? DateTime.now(),
              ),
            if (auth.legacyConfirmRequest != null)
              _LegacyConfirmOverlay(report: auth.legacyConfirmRequest!),
          ];
          if (overlays.isEmpty) return content;

          return Stack(fit: StackFit.expand, children: [content, ...overlays]);
        },
      ),
      ),
    );
  }
}

/// Branded splash screen shown while the app bootstraps local config/session.
class _BrandSplashScreen extends StatelessWidget {
  const _BrandSplashScreen();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      key: const Key('brand_splash_screen'),
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [PosColors.primary, PosColors.primaryDark],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 108,
                  height: 108,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.25),
                      width: 1.5,
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x33000000),
                        blurRadius: 24,
                        offset: Offset(0, 10),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(26),
                    child: Image.asset(
                      'assets/branding/app_icon.png',
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => const Icon(
                        Icons.storefront_rounded,
                        size: 56,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 20),
                const Text(
                  'MyshopPos',
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.4,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Smart Point of Sale',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w500,
                    color: Colors.white.withValues(alpha: 0.85),
                  ),
                ),
                const SizedBox(height: 32),
                const SizedBox(
                  width: 24,
                  height: 24,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shown while the license/account check does not allow POS access.
///
/// The shop data stays on this device. The user can retry the check, make a
/// backup of the local data, or log out.
class _AccessBlockedScreen extends ConsumerStatefulWidget {
  const _AccessBlockedScreen();

  @override
  ConsumerState<_AccessBlockedScreen> createState() =>
      _AccessBlockedScreenState();
}

class _AccessBlockedScreenState extends ConsumerState<_AccessBlockedScreen> {
  bool _retrying = false;
  bool _backingUp = false;

  Future<void> _retry() async {
    if (_retrying) return;
    setState(() => _retrying = true);
    try {
      await ref.read(authNotifierProvider.notifier).retryAccountCheck();
    } finally {
      if (mounted) setState(() => _retrying = false);
    }
  }

  Future<void> _backup() async {
    if (_backingUp) return;
    final session = ref.read(authNotifierProvider).session;
    if (session != null) {
      // Point the backup to this shop's own local database first so the
      // owner's data is never mixed with another account's data.
      ref.read(activeTenantIdProvider.notifier).setTenant(session.shop.id);
      ref
          .read(activeShopNameProvider.notifier)
          .setShopName(session.shop.name);
    }
    setState(() => _backingUp = true);
    try {
      await showBackupRestoreDialog(context);
    } finally {
      if (mounted) setState(() => _backingUp = false);
    }
  }

  Future<void> _logout() async {
    await ref.read(authNotifierProvider.notifier).logout();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authNotifierProvider);
    final session = auth.session;
    final status = auth.accountStatus;
    final isExpired =
        status == AccountAccessStatus.blocked ||
        status == AccountAccessStatus.graceExpired;
    final detail = auth.license?.noticeAt(DateTime.now()) ??
        (status == AccountAccessStatus.unknown
            ? 'အကောင့်နှင့် လိုင်စင် အခြေအနေကို မစစ်ဆေးရသေးပါ။'
            : auth.accountStatusMessage);

    return Scaffold(
      key: const Key('access_blocked_screen'),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                  side: const BorderSide(color: PosColors.border),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        isExpired
                            ? Icons.workspace_premium_outlined
                            : Icons.wifi_off_outlined,
                        size: 52,
                        color: PosColors.warning,
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'လိုင်စင်သက်တမ်းကုန်နေပါသည် / အင်တာနက်ချိတ်ဆက်ရန် လိုအပ်ပါသည်',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: PosColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        detail,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 13,
                          color: PosColors.textSecondary,
                        ),
                      ),
                      if (session != null) ...[
                        const SizedBox(height: 10),
                        Text(
                          '${session.shop.name} • ${session.fullName}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: PosColors.textPrimary,
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: PosColors.primaryLight,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: const Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              Icons.shield_outlined,
                              size: 18,
                              color: PosColors.primary,
                            ),
                            SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'သင့်ဆိုင်၏ အရောင်းနှင့် Stock ဒေတာများသည် ဤစက်ထဲတွင် လုံခြုံစွာ ရှိနေပါသည်။ လိုအပ်ပါက Backup ထုတ်သိမ်းနိုင်ပါသည်။',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: PosColors.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),
                      FilledButton.icon(
                        key: const Key('access_retry_button'),
                        onPressed: _retrying ? null : _retry,
                        icon: _retrying
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.refresh_rounded, size: 18),
                        label: const Text('ပြန်စစ်ဆေးမည်'),
                        style: FilledButton.styleFrom(
                          backgroundColor: PosColors.primary,
                          padding: const EdgeInsets.symmetric(vertical: 13),
                        ),
                      ),
                      const SizedBox(height: 10),
                      OutlinedButton.icon(
                        key: const Key('access_backup_button'),
                        onPressed: (_backingUp || _retrying) ? null : _backup,
                        icon: const Icon(Icons.backup_outlined, size: 18),
                        label: const Text('ဒေတာ Backup ထုတ်မည်'),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 13),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextButton.icon(
                        key: const Key('access_logout_button'),
                        onPressed: _retrying ? null : _logout,
                        icon: const Icon(
                          Icons.logout,
                          size: 18,
                          color: PosColors.danger,
                        ),
                        label: const Text(
                          'အကောင့်မှ ထွက်မည်',
                          style: TextStyle(color: PosColors.danger),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Asks the owner to confirm that old device data belongs to this account.
///
/// POS stays closed until the owner answers.
class _LegacyConfirmOverlay extends ConsumerWidget {
  const _LegacyConfirmOverlay({required this.report});

  final LegacyDatabaseReport report;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    return Material(
      key: const Key('legacy_owner_confirm_dialog'),
      color: Colors.black54,
      child: Center(
        child: Card(
          margin: const EdgeInsets.all(24),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.folder_shared_outlined,
                  size: 56,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(height: 12),
                Text(
                  'အကောင့်အဟောင်း ဒေတာ တွေ့ရသည်',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 12),
                Text(
                  'ဤစက်တွင် အကောင့်အဟောင်း၏ ဒေတာ (ပစ္စည်း '
                  '${report.productCount} မျိုး၊ အရောင်း ${report.saleCount} ခု) '
                  'ရှိသည်။ ဆိုင်အမည် တူသော်လည်း ပိုင်ရှင် တစ်ဦးတည်း '
                  'ဖြစ်ကြောင်း အလိုအလျောက် အတည်ပြုနိုင်ခြင်း မရှိပါ။ '
                  'ဤဒေတာသည် ဤအကောင့်ပိုင်ဖြစ်ကြောင်း သေချာမှသာ '
                  'ကူးယူပါ။',
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 20),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton(
                      key: const Key('decline_legacy_owner_button'),
                      onPressed: () => ref
                          .read(authNotifierProvider.notifier)
                          .resolveLegacyConfirm(false),
                      child: const Text('မကူးပါ'),
                    ),
                    const SizedBox(width: 12),
                    FilledButton(
                      key: const Key('confirm_legacy_owner_button'),
                      onPressed: () => ref
                          .read(authNotifierProvider.notifier)
                          .resolveLegacyConfirm(true),
                      child: const Text('အတည်ပြု ကူးမည်'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Full-screen warning shown before POS closes.
///
/// It counts down to [until] and then asks [AuthNotifier] to close POS.
class _AccessWarningOverlay extends ConsumerStatefulWidget {
  const _AccessWarningOverlay({required this.message, required this.until});

  final String message;
  final DateTime until;

  @override
  ConsumerState<_AccessWarningOverlay> createState() =>
      _AccessWarningOverlayState();
}

class _AccessWarningOverlayState extends ConsumerState<_AccessWarningOverlay> {
  Timer? _timer;
  int _secondsLeft = 0;
  bool _closing = false;

  @override
  void initState() {
    super.initState();
    _updateCountdown();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      _updateCountdown();
    });
  }

  @override
  void didUpdateWidget(covariant _AccessWarningOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.until != widget.until) {
      _updateCountdown();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _updateCountdown() {
    final left = widget.until.difference(DateTime.now()).inSeconds;
    final next = left < 0 ? 0 : left;
    if (next != _secondsLeft) {
      setState(() => _secondsLeft = next);
    }
    if (left <= 0) {
      _timer?.cancel();
      _timer = null;
      _closeNow();
    }
  }

  void _closeNow() {
    if (_closing) return;
    _closing = true;
    Future.microtask(() {
      if (!mounted) return;
      ref.read(authNotifierProvider.notifier).confirmAccessClose();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      key: const Key('access_warning_dialog'),
      color: Colors.black54,
      child: Center(
        child: Card(
          margin: const EdgeInsets.all(24),
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  size: 56,
                  color: theme.colorScheme.error,
                ),
                const SizedBox(height: 12),
                Text(
                  'သတိပေးချက်',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 12),
                Text(widget.message, textAlign: TextAlign.center),
                const SizedBox(height: 16),
                Text(
                  'POS ကို $_secondsLeft စက္ကန့်အတွင်း ပိတ်မည်။',
                  style: theme.textTheme.bodyMedium,
                ),
                const SizedBox(height: 20),
                FilledButton(
                  key: const Key('access_warning_close_button'),
                  onPressed: _closeNow,
                  child: const Text('POS ပိတ်မည်'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
