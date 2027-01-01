import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../l10n/ui.dart';

import '../l10n/app_language.dart';
import '../providers/auth_provider.dart';
import '../theme/pos_theme.dart';
import '../widgets/language_toggle.dart';
import '../widgets/pin_dialogs.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  late final TextEditingController _serverUrlController;
  bool _obscurePassword = true;
  bool _showServerSettings = false;
  bool _submittingLive = false;
  bool _submittingDemo = false;

  @override
  void initState() {
    super.initState();
    _serverUrlController = TextEditingController(
      text: ref.read(authNotifierProvider).serverUrl,
    );
  }

  @override
  void dispose() {
    _emailController.dispose();
    _passwordController.dispose();
    _serverUrlController.dispose();
    super.dispose();
  }

  Future<void> _startDemo() async {
    if (_submittingLive || _submittingDemo) return;
    setState(() => _submittingDemo = true);
    try {
      await ref.read(authNotifierProvider.notifier).startDemoMode();
    } finally {
      if (mounted) setState(() => _submittingDemo = false);
    }
  }

  Future<void> _submit() async {
    if (_submittingLive || _submittingDemo) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _submittingLive = true);
    try {
      final notifier = ref.read(authNotifierProvider.notifier);
      final ok = await notifier.configureConnection(
        useLiveServer: true,
        serverUrl: _serverUrlController.text,
      );
      if (!ok) return;
      await notifier.login(
        email: _emailController.text,
        password: _passwordController.text,
      );
    } finally {
      if (mounted) setState(() => _submittingLive = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(authNotifierProvider);

    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFE6F7F4), PosColors.surface, PosColors.surface],
            stops: [0, 0.45, 1],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Container(
                  padding: const EdgeInsets.all(24),
                  decoration: BoxDecoration(
                    color: PosColors.card,
                    borderRadius: BorderRadius.circular(24),
                    border: Border.all(color: PosColors.border),
                    boxShadow: PosShadows.raised,
                  ),
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 52,
                              height: 52,
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    PosColors.primary,
                                    PosColors.primaryDark,
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(16),
                                boxShadow: [
                                  BoxShadow(
                                    color: PosColors.primary.withValues(
                                      alpha: 0.28,
                                    ),
                                    blurRadius: 12,
                                    offset: const Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.point_of_sale,
                                color: Colors.white,
                                size: 28,
                              ),
                            ),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text(
                                    'MyshopPos',
                                    style: TextStyle(
                                      fontSize: 22,
                                      fontWeight: FontWeight.w700,
                                      color: PosColors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    'Live Server ချိတ်ဆက်မှု',
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: PosColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              key: const Key('toggle_server_settings'),
                              tooltip: tr('Server ချိန်ညှိရန်'),
                              onPressed: () {
                                setState(() {
                                  _showServerSettings = !_showServerSettings;
                                });
                              },
                              icon: Icon(
                                _showServerSettings
                                    ? Icons.settings
                                    : Icons.settings_outlined,
                                color: state.useLiveServer
                                    ? PosColors.primary
                                    : PosColors.textSecondary,
                              ),
                            ),
                            const LanguageToggleButton(),
                          ],
                        ),
                        if (_showServerSettings) ...[
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: PosColors.surface,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: PosColors.border),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const Row(
                                  children: [
                                    Icon(
                                      Icons.dns_outlined,
                                      size: 18,
                                      color: PosColors.primary,
                                    ),
                                    SizedBox(width: 8),
                                    Text(
                                      'Live Server',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: PosColors.textPrimary,
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                TextField(
                                  key: const Key('server_url_field'),
                                  controller: _serverUrlController,
                                  keyboardType: TextInputType.url,
                                  decoration: const InputDecoration(
                                    labelText: 'Backend Server URL (HTTPS)',
                                    hintText: 'https://pos.example.com',
                                    helperText: 'Production: https://<domain> | Debug emulator: http://10.0.2.2:3000',
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 20),
                        if (state.accessNotice != null) ...[
                          Container(
                            key: const Key('login_access_notice'),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: PosColors.warning.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: PosColors.warning.withValues(alpha: 0.4),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.wifi_off_outlined,
                                  color: PosColors.warning,
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    state.accessNotice!,
                                    style: const TextStyle(
                                      color: PosColors.textPrimary,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],
                        if (state.errorMessage != null) ...[
                          Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: PosColors.danger.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: PosColors.danger.withValues(alpha: 0.3),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Icon(
                                  Icons.error_outline,
                                  color: PosColors.danger,
                                  size: 20,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(
                                    state.errorMessage!,
                                    style: const TextStyle(
                                      color: PosColors.danger,
                                      fontSize: 13,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 16),
                        ],
                        TextFormField(
                          key: const Key('login_email_field'),
                          controller: _emailController,
                          keyboardType: TextInputType.emailAddress,
                          textInputAction: TextInputAction.next,
                          decoration: InputDecoration(
                            labelText: tr('အီးမေးလ်'),
                            hintText: 'name@example.com',
                            prefixIcon: const Icon(Icons.email_outlined),
                          ),
                          validator: (value) {
                            if (value == null || value.trim().isEmpty) {
                              return tr('အီးမေးလ် ထည့်သွင်းပါ');
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                        TextFormField(
                          key: const Key('login_password_field'),
                          controller: _passwordController,
                          obscureText: _obscurePassword,
                          textInputAction: TextInputAction.done,
                          onFieldSubmitted: (_) => _submit(),
                          decoration: InputDecoration(
                            labelText: tr('စကားဝှက်'),
                            prefixIcon: const Icon(Icons.lock_outline),
                            suffixIcon: IconButton(
                              onPressed: () {
                                setState(() {
                                  _obscurePassword = !_obscurePassword;
                                });
                              },
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                              ),
                            ),
                          ),
                          validator: (value) {
                            if (value == null || value.isEmpty) {
                              return tr('စကားဝှက် ထည့်သွင်းပါ');
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 20),
                        FilledButton(
                          key: const Key('login_submit_button'),
                          onPressed:
                              (state.isLoading ||
                                  _submittingLive ||
                                  _submittingDemo)
                              ? null
                              : _submit,
                          style: FilledButton.styleFrom(
                            backgroundColor: PosColors.primary,
                            padding: const EdgeInsets.symmetric(vertical: 16),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                            ),
                          ),
                          child: _submittingLive
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Text(
                                  'စနစ်ထဲသို့ ဝင်ရောက်မည်',
                                  style: TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                        ),
                        const SizedBox(height: 22),
                        OutlinedButton.icon(
                          key: const Key('pin_login_button'),
                          onPressed:
                              (state.isLoading ||
                                  _submittingLive ||
                                  _submittingDemo)
                              ? null
                              : () => showStaffPinSwitchDialog(context),
                          icon: const Icon(Icons.pin_outlined, size: 18),
                          label: const Text('ဝန်ထမ်း PIN ဖြင့် အမြန်ဝင်မည်'),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),
                        Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: PosColors.primaryLight,
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: PosColors.primary.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Text(
                                'အင်တာနက် သို့မဟုတ် အကောင့် မလိုပဲ နမူနာပစ္စည်းများနှင့် စမ်းသုံးကြည့်နိုင်ပါသည်။',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: PosColors.textSecondary,
                                ),
                              ),
                              const SizedBox(height: 8),
                              FilledButton.icon(
                                key: const Key('demo_login_button'),
                                onPressed:
                                    (state.isLoading ||
                                        _submittingLive ||
                                        _submittingDemo)
                                    ? null
                                    : _startDemo,
                                icon: _submittingDemo
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.play_circle_outline,
                                        size: 18,
                                      ),
                                label: const Text(
                                  'Demo စမ်းသုံးကြည့်မည်',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                style: FilledButton.styleFrom(
                                  backgroundColor: PosColors.primaryDark,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 12,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                            ],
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
      ),
    );
  }
}
