import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../l10n/ui.dart';

import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/shop_entities.dart';
import '../../domain/errors/pos_failure.dart';
import '../providers/auth_provider.dart';
import '../theme/pos_theme.dart';

/// Shows a PIN dialog for switching active staff (or logging in via PIN).
Future<bool> showStaffPinSwitchDialog(BuildContext context) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (_) => const StaffPinSwitchDialog(),
  );
  return result ?? false;
}

/// Returns an authorized [StaffMember] (current user if Manager/Owner, or via Manager PIN dialog).
Future<StaffMember?> requestManagerApproval(
  BuildContext context,
  WidgetRef ref, {
  required String actionTitle,
}) async {
  final session = ref.read(authNotifierProvider).session;
  if (session != null && session.role.isManagerOrOwner) {
    return StaffMember(
      userId: session.userId,
      email: session.email,
      fullName: session.fullName,
      role: session.role,
      pin: '',
    );
  }
  return showDialog<StaffMember>(
    context: context,
    builder: (_) => ManagerApprovalDialog(actionTitle: actionTitle),
  );
}

class StaffPinSwitchDialog extends ConsumerStatefulWidget {
  const StaffPinSwitchDialog({super.key});

  @override
  ConsumerState<StaffPinSwitchDialog> createState() =>
      _StaffPinSwitchDialogState();
}

class _StaffPinSwitchDialogState extends ConsumerState<StaffPinSwitchDialog> {
  final _pinController = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _submit([String? overridePin]) async {
    final pin = (overridePin ?? _pinController.text).trim();
    if (pin.isEmpty) {
      setState(() => _error = 'PIN နံပါတ် ထည့်သွင်းပါ။');
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    final ok = await ref
        .read(authNotifierProvider.notifier)
        .switchStaffByPin(pin);
    if (!mounted) return;
    if (ok) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _submitting = false;
        _error =
            ref.read(authNotifierProvider).errorMessage ??
            'PIN နံပါတ် မှားယွင်းနေပါသည်။';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentSession = ref.watch(
      authNotifierProvider.select((s) => s.session),
    );

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(
                    child: Text(
                      'ဝန်ထမ်း PIN ဖြင့် ပြောင်းဝင်ရန်',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(false),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              if (currentSession != null) ...[
                Text(
                  'လက်ရှိ: ${currentSession.fullName} (${currentSession.role.label})',
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: PosColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 10),
              ],
              TextField(
                key: const Key('staff_pin_field'),
                controller: _pinController,
                autofocus: true,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 6,
                onSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  labelText: 'ဝန်ထမ်း PIN',
                  hintText: 'ဝန်ထမ်း PIN ထည့်သွင်းပါ',
                  prefixIcon: const Icon(Icons.pin_outlined),
                  errorText: _error,
                ),
              ),
              const SizedBox(height: 8),
              _NumericPinPad(
                controller: _pinController,
                maxLength: 6,
                enabled: !_submitting,
                onChanged: () {
                  if (_error != null) {
                    setState(() => _error = null);
                  }
                },
              ),
              const SizedBox(height: 14),
              FilledButton(
                key: const Key('confirm_staff_pin_button'),
                onPressed: _submitting ? null : () => _submit(),
                style: FilledButton.styleFrom(
                  backgroundColor: PosColors.primary,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                ),
                child: const Text('အတည်ပြုမည်'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class ManagerApprovalDialog extends ConsumerStatefulWidget {
  const ManagerApprovalDialog({super.key, required this.actionTitle});

  final String actionTitle;

  @override
  ConsumerState<ManagerApprovalDialog> createState() =>
      _ManagerApprovalDialogState();
}

class _ManagerApprovalDialogState extends ConsumerState<ManagerApprovalDialog> {
  final _pinController = TextEditingController();
  bool _verifying = false;
  String? _error;

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _verify() async {
    final pin = _pinController.text.trim();
    if (pin.isEmpty) {
      setState(() => _error = 'Manager PIN ထည့်သွင်းပါ။');
      return;
    }
    setState(() {
      _verifying = true;
      _error = null;
    });
    try {
      final approver = await ref
          .read(authNotifierProvider.notifier)
          .verifyManagerPin(pin);
      if (!mounted) return;
      Navigator.of(context).pop(approver);
    } on PosException catch (e) {
      if (!mounted) return;
      setState(() {
        _verifying = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _verifying = false;
        _error = 'Manager PIN စစ်ဆေး၍ မရပါ။';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Manager ခွင့်ပြုချက် လိုအပ်ပါသည်'),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 360),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'လုပ်ဆောင်ချက်: ${widget.actionTitle}',
                style: const TextStyle(
                  fontSize: 13,
                  color: PosColors.textSecondary,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const Key('manager_pin_field'),
                controller: _pinController,
                autofocus: true,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 6,
                onSubmitted: (_) => _verify(),
                decoration: InputDecoration(
                  labelText: 'Manager / Owner PIN',
                  hintText: 'Manager / Owner PIN ထည့်သွင်းပါ',
                  prefixIcon: const Icon(Icons.verified_user_outlined),
                  errorText: _error,
                ),
              ),
              const SizedBox(height: 8),
              _NumericPinPad(
                controller: _pinController,
                maxLength: 6,
                enabled: !_verifying,
                onChanged: () {
                  if (_error != null) {
                    setState(() => _error = null);
                  }
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: _verifying ? null : () => Navigator.of(context).pop(),
          child: const Text('မလုပ်တော့ပါ'),
        ),
        FilledButton(
          key: const Key('confirm_manager_pin_button'),
          onPressed: _verifying ? null : _verify,
          child: const Text('ခွင့်ပြုမည်'),
        ),
      ],
    );
  }
}

class VoidRefundPayload {
  const VoidRefundPayload({required this.reason, required this.approver});

  final String reason;
  final StaffMember approver;
}

Future<VoidRefundPayload?> showVoidOrRefundDialog(
  BuildContext context,
  WidgetRef ref, {
  required SaleStatus targetStatus,
  required String invoiceNumber,
}) async {
  final session = ref.read(authNotifierProvider).session;
  final needsManagerPin = !(session?.role.isManagerOrOwner ?? false);

  return showDialog<VoidRefundPayload>(
    context: context,
    builder: (_) => _VoidRefundDialog(
      targetStatus: targetStatus,
      invoiceNumber: invoiceNumber,
      needsManagerPin: needsManagerPin,
      currentSession: session,
    ),
  );
}

class _VoidRefundDialog extends ConsumerStatefulWidget {
  const _VoidRefundDialog({
    required this.targetStatus,
    required this.invoiceNumber,
    required this.needsManagerPin,
    required this.currentSession,
  });

  final SaleStatus targetStatus;
  final String invoiceNumber;
  final bool needsManagerPin;
  final UserSession? currentSession;

  @override
  ConsumerState<_VoidRefundDialog> createState() => _VoidRefundDialogState();
}

class _VoidRefundDialogState extends ConsumerState<_VoidRefundDialog> {
  final _reasonController = TextEditingController();
  final _pinController = TextEditingController();
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _reasonController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final reason = _reasonController.text.trim();
    if (reason.isEmpty) {
      setState(() => _error = 'အကြောင်းအရင်း ထည့်သွင်းပါ။');
      return;
    }

    setState(() {
      _submitting = true;
      _error = null;
    });

    try {
      final StaffMember approver;
      if (widget.needsManagerPin) {
        approver = await ref
            .read(authNotifierProvider.notifier)
            .verifyManagerPin(_pinController.text.trim());
      } else {
        final s = widget.currentSession!;
        approver = StaffMember(
          userId: s.userId,
          email: s.email,
          fullName: s.fullName,
          role: s.role,
          pin: '',
        );
      }
      if (!mounted) return;
      Navigator.of(context)
          .pop(VoidRefundPayload(reason: reason, approver: approver));
    } on PosException catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = 'အတည်ပြု၍ မရပါ။';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isVoid = widget.targetStatus == SaleStatus.voided;
    return AlertDialog(
      title: Text(
        isVoid ? 'ဘောင်ချာပယ်ဖျက်မည် (Void)' : 'ငွေပြန်အမ်းမည် (Refund)',
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'ပြေစာ: ${widget.invoiceNumber}',
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: PosColors.textSecondary,
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const Key('void_refund_reason_field'),
              controller: _reasonController,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: 'အကြောင်းအရင်း *',
                hintText: 'ဥပမာ - ပစ္စည်းမှားရိုက်မိ / ပြန်လဲလှယ်',
              ),
            ),
            if (widget.needsManagerPin) ...[
              const SizedBox(height: 12),
              TextField(
                key: const Key('void_refund_manager_pin_field'),
                controller: _pinController,
                obscureText: true,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Manager / Owner PIN *',
                  hintText: 'Manager / Owner PIN ထည့်သွင်းပါ',
                  prefixIcon: const Icon(Icons.verified_user_outlined),
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: const TextStyle(color: PosColors.danger, fontSize: 12.5),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(),
          child: const Text('မလုပ်တော့ပါ'),
        ),
        FilledButton(
          key: const Key('confirm_void_refund_button'),
          onPressed: _submitting ? null : _submit,
          style: FilledButton.styleFrom(backgroundColor: PosColors.danger),
          child: Text(isVoid ? 'Void လုပ်မည်' : 'Refund လုပ်မည်'),
        ),
      ],
    );
  }
}

/// Touch-friendly 3x4 numeric keypad for fast POS PIN entry.
class _NumericPinPad extends StatelessWidget {
  const _NumericPinPad({
    required this.controller,
    required this.maxLength,
    required this.enabled,
    this.onChanged,
  });

  final TextEditingController controller;
  final int maxLength;
  final bool enabled;
  final VoidCallback? onChanged;

  void _appendDigit(String digit) {
    if (!enabled) return;
    if (controller.text.length >= maxLength) return;
    final next = '${controller.text}$digit';
    controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    onChanged?.call();
  }

  void _backspace() {
    if (!enabled || controller.text.isEmpty) return;
    final next = controller.text.substring(0, controller.text.length - 1);
    controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    onChanged?.call();
  }

  void _clear() {
    if (!enabled || controller.text.isEmpty) return;
    controller.clear();
    onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _buildRow(const ['1', '2', '3']),
        const SizedBox(height: 8),
        _buildRow(const ['4', '5', '6']),
        const SizedBox(height: 8),
        _buildRow(const ['7', '8', '9']),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: _PinPadKey(
                key: const Key('pin_pad_clear'),
                enabled: enabled,
                onTap: _clear,
                backgroundColor: PosColors.surfaceMuted,
                child: const Text(
                  'ရှင်း',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w600,
                    color: PosColors.textSecondary,
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _PinPadKey(
                key: const Key('pin_pad_digit_0'),
                enabled: enabled,
                onTap: () => _appendDigit('0'),
                child: const Text(
                  '0',
                  style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: _PinPadKey(
                key: const Key('pin_pad_backspace'),
                enabled: enabled,
                onTap: _backspace,
                backgroundColor: PosColors.surfaceMuted,
                child: const Icon(
                  Icons.backspace_outlined,
                  size: 20,
                  color: PosColors.textSecondary,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildRow(List<String> digits) {
    return Row(
      children: [
        for (var i = 0; i < digits.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: _PinPadKey(
              key: Key('pin_pad_digit_${digits[i]}'),
              enabled: enabled,
              onTap: () => _appendDigit(digits[i]),
              child: Text(
                digits[i],
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class _PinPadKey extends StatelessWidget {
  const _PinPadKey({
    super.key,
    required this.enabled,
    required this.onTap,
    required this.child,
    this.backgroundColor = PosColors.surface,
  });

  final bool enabled;
  final VoidCallback onTap;
  final Widget child;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: backgroundColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: const BorderSide(color: PosColors.border),
      ),
      child: InkWell(
        onTap: enabled ? onTap : null,
        borderRadius: BorderRadius.circular(12),
        child: SizedBox(
          height: 46,
          child: Center(child: child),
        ),
      ),
    );
  }
}
