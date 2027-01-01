import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../l10n/ui.dart';

import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/sale_entities.dart';
import '../../domain/entities/shop_entities.dart';
import '../../domain/errors/pos_failure.dart';
import '../providers/auth_provider.dart';
import '../theme/pos_theme.dart';
import '../utils/formatters.dart';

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

class _StaffPinSwitchDialogState extends ConsumerState<StaffPinSwitchDialog>
    with SingleTickerProviderStateMixin {
  static const int _minPinLength = 4;
  static const int _maxPinLength = 6;

  final _pinController = TextEditingController();
  late final AnimationController _shakeController;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _shakeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 380),
    );
  }

  @override
  void dispose() {
    _shakeController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  void _triggerErrorFeedback() {
    HapticFeedback.heavyImpact();
    _shakeController.forward(from: 0);
  }

  Future<void> _submit([String? overridePin]) async {
    final pin = (overridePin ?? _pinController.text).trim();
    if (pin.isEmpty) {
      setState(() => _error = 'PIN နံပါတ် ထည့်သွင်းပါ။');
      _triggerErrorFeedback();
      return;
    }
    if (pin.length < _minPinLength) {
      setState(() => _error = 'PIN နံပါတ် အနည်းဆုံး ၄ လုံး ထည့်သွင်းပါ။');
      _triggerErrorFeedback();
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
      HapticFeedback.mediumImpact();
      Navigator.of(context).pop(true);
    } else {
      _pinController.clear();
      setState(() {
        _submitting = false;
        _error =
            ref.read(authNotifierProvider).errorMessage ??
            'PIN နံပါတ် မှားယွင်းနေပါသည်။';
      });
      _triggerErrorFeedback();
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentSession = ref.watch(
      authNotifierProvider.select((s) => s.session),
    );

    return Dialog(
      backgroundColor: PosColors.cardOf(context),
      surfaceTintColor: Colors.transparent,
      elevation: 10,
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 344),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(22, 16, 22, 18),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Top bar: centered icon badge + close button
              Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: PosColors.primarySoftOf(context),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: PosColors.primaryLightOf(context),
                        width: 1.5,
                      ),
                    ),
                    child: const Icon(
                      Icons.badge_outlined,
                      color: PosColors.primary,
                      size: 24,
                    ),
                  ),
                  Align(
                    alignment: Alignment.centerRight,
                    child: IconButton(
                      onPressed: _submitting
                          ? null
                          : () => Navigator.of(context).pop(false),
                      icon: const Icon(
                        Icons.close_rounded,
                        color: PosColors.textMuted,
                      ),
                      style: IconButton.styleFrom(
                        backgroundColor: PosColors.surfaceMutedOf(context),
                        minimumSize: const Size(36, 36),
                        padding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Text(
                'ဝန်ထမ်း PIN ဖြင့် ပြောင်းဝင်ရန်',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: PosColors.textPrimary,
                  letterSpacing: -0.2,
                ),
              ),
              if (currentSession != null) ...[
                const SizedBox(height: 8),
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: PosColors.surfaceOf(context),
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: PosColors.borderOf(context)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.person_outline_rounded,
                          size: 14,
                          color: PosColors.textSecondary,
                        ),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            '${currentSession.fullName} · ${currentSession.role.label}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: PosColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              // PIN dots display with invisible hardware-keyboard-friendly TextField
              // (keyboardType: TextInputType.none ensures OS soft keyboard never pops up)
              AnimatedBuilder(
                animation: _shakeController,
                builder: (context, child) {
                  final t = _shakeController.value;
                  final dx = t == 0
                      ? 0.0
                      : math.sin(t * math.pi * 4) * 8.0 * (1.0 - t);
                  return Transform.translate(offset: Offset(dx, 0), child: child);
                },
                child: ValueListenableBuilder<TextEditingValue>(
                  valueListenable: _pinController,
                  builder: (context, value, _) {
                    final enteredLength = value.text.length;
                    final hasError = _error != null;
                    return Container(
                      height: 58,
                      decoration: BoxDecoration(
                        color: hasError
                            ? PosColors.danger.withValues(alpha: 0.08)
                            : PosColors.surfaceOf(context),
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: hasError
                              ? PosColors.danger
                              : enteredLength > 0
                              ? PosColors.primary.withValues(alpha: 0.55)
                              : PosColors.borderOf(context),
                          width: hasError || enteredLength > 0 ? 1.5 : 1,
                        ),
                      ),
                      child: Stack(
                        alignment: Alignment.center,
                        children: [
                          // Hidden TextField: preserves physical keyboard input & widget tests
                          // without ever opening the mobile soft keyboard.
                          Positioned.fill(
                            child: Opacity(
                              opacity: 0,
                              child: TextField(
                                key: const Key('staff_pin_field'),
                                controller: _pinController,
                                autofocus: false,
                                obscureText: true,
                                keyboardType: TextInputType.none,
                                showCursor: false,
                                enableInteractiveSelection: false,
                                maxLength: _maxPinLength,
                                inputFormatters: [
                                  FilteringTextInputFormatter.digitsOnly,
                                  LengthLimitingTextInputFormatter(
                                    _maxPinLength,
                                  ),
                                ],
                                onChanged: (_) {
                                  if (_error != null) {
                                    setState(() => _error = null);
                                  }
                                },
                                onSubmitted: (_) => _submit(),
                                decoration: const InputDecoration(
                                  border: InputBorder.none,
                                  counterText: '',
                                  contentPadding: EdgeInsets.zero,
                                ),
                              ),
                            ),
                          ),
                          // Animated PIN dots
                          IgnorePointer(
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: List.generate(_maxPinLength, (index) {
                                final filled = index < enteredLength;
                                final isNext = index == enteredLength;
                                return AnimatedContainer(
                                  duration: const Duration(milliseconds: 140),
                                  curve: Curves.easeOutBack,
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                  ),
                                  width: filled ? 15 : 12,
                                  height: filled ? 15 : 12,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: filled
                                        ? (hasError
                                              ? PosColors.danger
                                              : PosColors.primary)
                                        : Colors.transparent,
                                    border: Border.all(
                                      color: filled
                                          ? (hasError
                                                ? PosColors.danger
                                                : PosColors.primary)
                                          : hasError
                                          ? PosColors.danger.withValues(
                                              alpha: 0.5,
                                            )
                                          : isNext
                                          ? PosColors.primary.withValues(
                                              alpha: 0.65,
                                            )
                                          : PosColors.borderStrongOf(context),
                                      width: filled ? 0 : 1.8,
                                    ),
                                  ),
                                );
                              }),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
              // Fixed-height feedback line so dialog height stays steady
              SizedBox(
                height: 28,
                child: Center(
                  child: _error != null
                      ? Text(
                          _error!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: PosColors.danger,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        )
                      : const Text(
                          'ဝန်ထမ်း PIN (၄–၆ လုံး) ထည့်သွင်းပါ',
                          style: TextStyle(
                            color: PosColors.textMuted,
                            fontSize: 12,
                          ),
                        ),
                ),
              ),
              const SizedBox(height: 8),
              _NumericPinPad(
                controller: _pinController,
                maxLength: _maxPinLength,
                enabled: !_submitting,
                circularStyle: true,
                onChanged: () {
                  if (_error != null) {
                    setState(() => _error = null);
                  }
                },
              ),
              const SizedBox(height: 14),
              ValueListenableBuilder<TextEditingValue>(
                valueListenable: _pinController,
                builder: (context, value, _) {
                  final hasPin = value.text.trim().isNotEmpty;
                  return SizedBox(
                    height: 48,
                    child: FilledButton(
                      key: const Key('confirm_staff_pin_button'),
                      onPressed: _submitting ? null : () => _submit(),
                      style: FilledButton.styleFrom(
                        backgroundColor: hasPin
                            ? PosColors.primary
                            : PosColors.primary.withValues(alpha: 0.55),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        elevation: 0,
                      ),
                      child: _submitting
                          ? const SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: Colors.white,
                              ),
                            )
                          : const Text(
                              'အတည်ပြုမည်',
                              style: TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                    ),
                  );
                },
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
    if (pin.length < 4) {
      setState(() => _error = 'Manager PIN အနည်းဆုံး ၄ လုံး ထည့်သွင်းပါ။');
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
                  hintText: 'Manager / Owner PIN (၄–၆ လုံး) ထည့်သွင်းပါ',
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
  const VoidRefundPayload({
    required this.reason,
    required this.approver,
    this.restockItems = true,
    this.partialRefundQtys,
  });

  final String reason;
  final StaffMember approver;
  final bool restockItems;
  final Map<int, double>? partialRefundQtys;
}

Future<VoidRefundPayload?> showVoidOrRefundDialog(
  BuildContext context,
  WidgetRef ref, {
  required SaleStatus targetStatus,
  required String invoiceNumber,
  SaleReceipt? receipt,
}) async {
  final session = ref.read(authNotifierProvider).session;
  final needsManagerPin = !(session?.role.isManagerOrOwner ?? false);

  return showDialog<VoidRefundPayload>(
    context: context,
    builder: (_) => _VoidRefundDialog(
      targetStatus: targetStatus,
      invoiceNumber: invoiceNumber,
      receipt: receipt,
      needsManagerPin: needsManagerPin,
      currentSession: session,
    ),
  );
}

class _VoidRefundDialog extends ConsumerStatefulWidget {
  const _VoidRefundDialog({
    required this.targetStatus,
    required this.invoiceNumber,
    this.receipt,
    required this.needsManagerPin,
    required this.currentSession,
  });

  final SaleStatus targetStatus;
  final String invoiceNumber;
  final SaleReceipt? receipt;
  final bool needsManagerPin;
  final UserSession? currentSession;

  @override
  ConsumerState<_VoidRefundDialog> createState() => _VoidRefundDialogState();
}

class _VoidRefundDialogState extends ConsumerState<_VoidRefundDialog> {
  final _reasonController = TextEditingController();
  final _pinController = TextEditingController();
  bool _submitting = false;
  bool _restockItems = true;
  bool _partialMode = false;
  late final Map<int, double> _selectedQtys;
  String? _error;

  @override
  void initState() {
    super.initState();
    _selectedQtys = <int, double>{
      if (widget.receipt != null)
        for (var i = 0; i < widget.receipt!.items.length; i++) i: 0,
    };
  }

  @override
  void dispose() {
    _reasonController.dispose();
    _pinController.dispose();
    super.dispose();
  }

  bool get _canPartialRefund =>
      widget.targetStatus == SaleStatus.refunded &&
      widget.receipt != null &&
      widget.receipt!.items.isNotEmpty;

  int get _partialRefundTotal {
    final receipt = widget.receipt;
    if (receipt == null) return 0;
    var sum = 0;
    for (var i = 0; i < receipt.items.length; i++) {
      final line = receipt.items[i];
      final q = (_selectedQtys[i] ?? 0).clamp(0.0, line.qty);
      if (q > 0 && line.qty > 0) {
        sum += (line.lineTotal * (q / line.qty)).round();
      }
    }
    return sum.clamp(0, receipt.totalAmount);
  }

  void _stepQty(int index, double delta) {
    final line = widget.receipt!.items[index];
    final current = _selectedQtys[index] ?? 0;
    final step = line.qty == line.qty.roundToDouble() ? 1.0 : line.qty;
    final next = (current + (delta > 0 ? step : -step)).clamp(0.0, line.qty);
    setState(() {
      _selectedQtys[index] = next.toDouble();
      _error = null;
    });
  }

  Future<void> _submit() async {
    final reason = _reasonController.text.trim();
    if (reason.isEmpty) {
      setState(() => _error = 'အကြောင်းအရင်း ထည့်သွင်းပါ။');
      return;
    }

    Map<int, double>? partialQtys;
    if (_canPartialRefund && _partialMode) {
      final hasAny = _selectedQtys.values.any((q) => q > 0);
      if (!hasAny) {
        setState(() => _error = 'ပြန်အမ်းမည့် ပစ္စည်း အနည်းဆုံး ၁ ခု ရွေးချယ်ပါ။');
        return;
      }
      partialQtys = Map<int, double>.from(_selectedQtys);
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
      Navigator.of(context).pop(
        VoidRefundPayload(
          reason: reason,
          approver: approver,
          restockItems: _restockItems,
          partialRefundQtys: partialQtys,
        ),
      );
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
    final receipt = widget.receipt;

    return AlertDialog(
      title: Text(
        isVoid ? 'ဘောင်ချာပယ်ဖျက်မည်' : 'ငွေပြန်အမ်းမည်',
      ),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: SingleChildScrollView(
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
              if (_canPartialRefund) ...[
                const SizedBox(height: 10),
                SegmentedButton<bool>(
                  key: const Key('refund_mode_segmented'),
                  showSelectedIcon: false,
                  segments: const [
                    ButtonSegment<bool>(
                      value: false,
                      label: Text('ဘောင်ချာအပြည့်'),
                    ),
                    ButtonSegment<bool>(
                      value: true,
                      label: Text('ပစ္စည်းရွေးပြန်အမ်း'),
                    ),
                  ],
                  selected: {_partialMode},
                  onSelectionChanged: _submitting
                      ? null
                      : (s) => setState(() {
                          _partialMode = s.first;
                          _error = null;
                        }),
                ),
              ],
              if (_canPartialRefund && _partialMode && receipt != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: PosColors.surface,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: PosColors.border),
                  ),
                  child: Column(
                    children: [
                      for (var i = 0; i < receipt.items.length; i++) ...[
                        if (i > 0)
                          const Divider(height: 10, color: PosColors.border),
                        Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    receipt.items[i].productName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    '${formatQty(receipt.items[i].qty)} ${receipt.items[i].unitName} • ${formatMmk(receipt.items[i].lineTotal)}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: PosColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            IconButton(
                              key: Key('partial_refund_dec_$i'),
                              visualDensity: VisualDensity.compact,
                              onPressed: (_selectedQtys[i] ?? 0) > 0
                                  ? () => _stepQty(i, -1)
                                  : null,
                              icon: const Icon(
                                Icons.remove_circle_outline,
                                size: 20,
                              ),
                            ),
                            SizedBox(
                              width: 28,
                              child: Text(
                                formatQty(_selectedQtys[i] ?? 0),
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            IconButton(
                              key: Key('partial_refund_inc_$i'),
                              visualDensity: VisualDensity.compact,
                              onPressed:
                                  (_selectedQtys[i] ?? 0) < receipt.items[i].qty
                                  ? () => _stepQty(i, 1)
                                  : null,
                              icon: const Icon(
                                Icons.add_circle_outline,
                                size: 20,
                                color: PosColors.primary,
                              ),
                            ),
                          ],
                        ),
                      ],
                      const Divider(height: 12, color: PosColors.border),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'ပြန်အမ်းငွေ စုစုပေါင်း',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            formatMmk(_partialRefundTotal),
                            key: const Key('partial_refund_total_text'),
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w800,
                              color: PosColors.danger,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 10),
              SwitchListTile.adaptive(
                key: const Key('refund_restock_switch'),
                contentPadding: EdgeInsets.zero,
                dense: true,
                value: _restockItems,
                onChanged: _submitting
                    ? null
                    : (v) => setState(() => _restockItems = v),
                title: const Text(
                  'Stock ပြန်ပေါင်းထည့်မည်',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                subtitle: Text(
                  _restockItems
                      ? 'ပြန်အမ်းပစ္စည်းကို လက်ကျန်စာရင်းထဲ ပြန်ထည့်မည်'
                      : 'ပျက်စီး/ဖောက်ပြီး — Stock ထဲ ပြန်မထည့်ပါ',
                  style: const TextStyle(fontSize: 11.5),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const Key('void_refund_reason_field'),
                controller: _reasonController,
                autofocus: !_partialMode,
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
                  decoration: const InputDecoration(
                    labelText: 'Manager / Owner PIN *',
                    hintText: 'Manager / Owner PIN ထည့်သွင်းပါ',
                    prefixIcon: Icon(Icons.verified_user_outlined),
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 8),
                Text(
                  _error!,
                  style: const TextStyle(
                    color: PosColors.danger,
                    fontSize: 12.5,
                  ),
                ),
              ],
            ],
          ),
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
          child: Text(isVoid ? 'ပယ်ဖျက်မည်' : 'ငွေပြန်အမ်းမည်'),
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
    this.circularStyle = false,
  });

  final TextEditingController controller;
  final int maxLength;
  final bool enabled;
  final VoidCallback? onChanged;
  final bool circularStyle;

  void _appendDigit(String digit) {
    if (!enabled) return;
    if (controller.text.length >= maxLength) return;
    HapticFeedback.lightImpact();
    final next = '${controller.text}$digit';
    controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    onChanged?.call();
  }

  void _backspace() {
    if (!enabled || controller.text.isEmpty) return;
    HapticFeedback.selectionClick();
    final next = controller.text.substring(0, controller.text.length - 1);
    controller.value = TextEditingValue(
      text: next,
      selection: TextSelection.collapsed(offset: next.length),
    );
    onChanged?.call();
  }

  void _clear() {
    if (!enabled || controller.text.isEmpty) return;
    HapticFeedback.selectionClick();
    controller.clear();
    onChanged?.call();
  }

  @override
  Widget build(BuildContext context) {
    final rowGap = circularStyle ? 10.0 : 8.0;
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final hasDigits = value.text.isNotEmpty;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            _buildRow(const ['1', '2', '3']),
            SizedBox(height: rowGap),
            _buildRow(const ['4', '5', '6']),
            SizedBox(height: rowGap),
            _buildRow(const ['7', '8', '9']),
            SizedBox(height: rowGap),
            Row(
              children: [
                Expanded(
                  child: _PinPadKey(
                    key: const Key('pin_pad_clear'),
                    enabled: enabled && (!circularStyle || hasDigits),
                    onTap: _clear,
                    circularStyle: circularStyle,
                    isUtility: true,
                    backgroundColor: circularStyle
                        ? Colors.transparent
                        : PosColors.surfaceMutedOf(context),
                    child: Text(
                      'ရှင်း',
                      style: TextStyle(
                        fontSize: circularStyle ? 13 : 13.5,
                        fontWeight: FontWeight.w600,
                        color: (!circularStyle || hasDigits)
                            ? PosColors.textSecondary
                            : PosColors.textMuted.withValues(alpha: 0.45),
                      ),
                    ),
                  ),
                ),
                SizedBox(width: circularStyle ? 12 : 8),
                Expanded(
                  child: _PinPadKey(
                    key: const Key('pin_pad_digit_0'),
                    enabled: enabled,
                    onTap: () => _appendDigit('0'),
                    circularStyle: circularStyle,
                    child: Text(
                      '0',
                      style: TextStyle(
                        fontSize: circularStyle ? 22 : 18,
                        fontWeight: circularStyle
                            ? FontWeight.w600
                            : FontWeight.w700,
                        color: PosColors.textPrimary,
                      ),
                    ),
                  ),
                ),
                SizedBox(width: circularStyle ? 12 : 8),
                Expanded(
                  child: _PinPadKey(
                    key: const Key('pin_pad_backspace'),
                    enabled: enabled && (!circularStyle || hasDigits),
                    onTap: _backspace,
                    circularStyle: circularStyle,
                    isUtility: true,
                    backgroundColor: circularStyle
                        ? Colors.transparent
                        : PosColors.surfaceMutedOf(context),
                    child: Icon(
                      Icons.backspace_outlined,
                      size: circularStyle ? 22 : 20,
                      color: (!circularStyle || hasDigits)
                          ? PosColors.textSecondary
                          : PosColors.textMuted.withValues(alpha: 0.45),
                    ),
                  ),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _buildRow(List<String> digits) {
    return Row(
      children: [
        for (var i = 0; i < digits.length; i++) ...[
          if (i > 0) SizedBox(width: circularStyle ? 12 : 8),
          Expanded(
            child: _PinPadKey(
              key: Key('pin_pad_digit_${digits[i]}'),
              enabled: enabled,
              onTap: () => _appendDigit(digits[i]),
              circularStyle: circularStyle,
              child: Text(
                digits[i],
                style: TextStyle(
                  fontSize: circularStyle ? 22 : 18,
                  fontWeight: circularStyle
                      ? FontWeight.w600
                      : FontWeight.w700,
                  color: PosColors.textPrimary,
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
    this.backgroundColor,
    this.circularStyle = false,
    this.isUtility = false,
  });

  final bool enabled;
  final VoidCallback onTap;
  final Widget child;
  final Color? backgroundColor;
  final bool circularStyle;
  final bool isUtility;

  @override
  Widget build(BuildContext context) {
    final bg = backgroundColor ?? PosColors.surfaceMutedOf(context);
    final borderColor = PosColors.borderOf(context);
    if (circularStyle) {
      return Center(
        child: Material(
          color: bg,
          shape: CircleBorder(
            side: isUtility ? BorderSide.none : BorderSide(color: borderColor),
          ),
          child: InkWell(
            onTap: enabled ? onTap : null,
            customBorder: const CircleBorder(),
            splashColor: PosColors.primaryLightOf(
              context,
            ).withValues(alpha: 0.6),
            highlightColor: PosColors.primarySoftOf(context),
            child: SizedBox(
              width: 54,
              height: 54,
              child: Center(child: child),
            ),
          ),
        ),
      );
    }

    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: borderColor),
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
