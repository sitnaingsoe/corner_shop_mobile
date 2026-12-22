import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'data/local/app_database.dart';
import 'presentation/l10n/app_language.dart';
import 'presentation/l10n/ui.dart';
import 'presentation/providers/auth_provider.dart';
import 'presentation/screens/login_screen.dart';
import 'presentation/screens/pos_screen.dart';
import 'presentation/theme/pos_theme.dart';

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
      ref.read(authNotifierProvider.notifier).initialize();
    });
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(
      authNotifierProvider.select(
        (s) => (
          isBootstrapping: s.isBootstrapping,
          isAuthenticated: s.isAuthenticated,
          hasPosAccess: s.hasPosAccess,
          accessWarning: s.accessWarning,
          accessWarningUntil: s.accessWarningUntil,
          legacyConfirmRequest: s.legacyConfirmRequest,
        ),
      ),
    );

    return ValueListenableBuilder<AppLanguage>(
      valueListenable: appLanguageListenable,
      builder: (context, _, _) => MaterialApp(
      title: 'Corner Shop POS',
      debugShowCheckedModeBanner: false,
      theme: buildPosTheme(),
      home: Builder(
        builder: (_) {
          final Widget content;
          if (auth.isBootstrapping) {
            content = const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
          } else if (!auth.isAuthenticated) {
            content = const LoginScreen();
          } else if (!auth.hasPosAccess) {
            // POS opens only after the server license allows use.
            content = const Scaffold(
              body: Center(child: CircularProgressIndicator()),
            );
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
