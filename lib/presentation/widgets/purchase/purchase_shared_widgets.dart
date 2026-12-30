part of '../purchase_management_view.dart';

enum _PoFilter { all, open, received }

enum _PoViewMode { compact, detailed }

final ButtonStyle _compactOutlinedActionStyle = OutlinedButton.styleFrom(
  visualDensity: VisualDensity.compact,
  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
  minimumSize: const Size(0, 36),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
);

final ButtonStyle _compactTonalActionStyle = FilledButton.styleFrom(
  backgroundColor: PosColors.primaryLight,
  foregroundColor: PosColors.primaryDark,
  visualDensity: VisualDensity.compact,
  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
  minimumSize: const Size(0, 36),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
);

final ButtonStyle _compactDangerActionStyle = FilledButton.styleFrom(
  backgroundColor: PosColors.danger,
  foregroundColor: Colors.white,
  visualDensity: VisualDensity.compact,
  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
  minimumSize: const Size(0, 36),
  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
  textStyle: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
);

class _PurchaseEmptyState extends StatelessWidget {
  const _PurchaseEmptyState({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          width: 52,
          height: 52,
          decoration: const BoxDecoration(
            color: PosColors.surfaceMuted,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 26, color: PosColors.textMuted),
        ),
        const SizedBox(height: 10),
        Text(
          text,
          textAlign: TextAlign.center,
          style: const TextStyle(
            color: PosColors.textSecondary,
            fontSize: 13.5,
          ),
        ),
      ],
    );
  }
}

class _InfoPill extends StatelessWidget {
  const _InfoPill({
    required this.icon,
    required this.text,
  });

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: PosColors.surface,
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: PosColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: PosColors.textSecondary),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: PosColors.textSecondary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PoModalHeader extends StatelessWidget {
  const _PoModalHeader({
    required this.icon,
    required this.title,
    this.subtitle,
    required this.onClose,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 14, 10, 14),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: PosColors.primaryLight,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, color: PosColors.primaryDark, size: 22),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16.5,
                    fontWeight: FontWeight.w800,
                    color: PosColors.textPrimary,
                  ),
                ),
                if (subtitle != null && subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: PosColors.textSecondary,
                    ),
                  ),
                ],
              ],
            ),
          ),
          IconButton(
            onPressed: onClose,
            tooltip: tr('ပိတ်မည်'),
            icon: const Icon(Icons.close, color: PosColors.textSecondary),
          ),
        ],
      ),
    );
  }
}

class _PoStepSection extends StatelessWidget {
  const _PoStepSection({
    required this.step,
    required this.title,
    this.subtitle,
    required this.child,
  });

  final String step;
  final String title;
  final String? subtitle;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: PosColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 24,
                height: 24,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: PosColors.primary,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  step,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: PosColors.textPrimary,
                      ),
                    ),
                    if (subtitle != null && subtitle!.isNotEmpty)
                      Text(
                        subtitle!,
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: PosColors.textSecondary,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}

class _PoErrorBanner extends StatelessWidget {
  const _PoErrorBanner({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: PosColors.danger.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: PosColors.danger.withValues(alpha: 0.3)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.error_outline_rounded,
            size: 18,
            color: PosColors.danger,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: PosColors.danger,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PoSummaryChip extends StatelessWidget {
  const _PoSummaryChip({
    required this.label,
    required this.value,
    this.valueColor = PosColors.textPrimary,
    this.backgroundColor = PosColors.surfaceMuted,
  });

  final String label;
  final String value;
  final Color valueColor;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: PosColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: PosColors.textSecondary,
            ),
          ),
          const SizedBox(height: 1),
          Text(
            value,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w800,
              color: valueColor,
            ),
          ),
        ],
      ),
    );
  }
}

IconData _paymentMethodIcon(PaymentMethod method) {
  return switch (method) {
    PaymentMethod.cash => Icons.payments_outlined,
    PaymentMethod.mobileWallet => Icons.account_balance_wallet_outlined,
    PaymentMethod.card => Icons.credit_card_outlined,
    PaymentMethod.bankTransfer => Icons.account_balance_outlined,
    PaymentMethod.credit => Icons.schedule_outlined,
  };
}

InputDecoration _poDropdownDecoration({
  required String labelText,
  Widget? prefixIcon,
  bool isDense = false,
}) {
  return InputDecoration(
    labelText: tr(labelText),
    prefixIcon: prefixIcon,
    isDense: isDense,
    filled: true,
    fillColor: Colors.white,
    contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    border: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: PosColors.border),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: PosColors.border),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: const BorderSide(color: PosColors.primary, width: 1.5),
    ),
  );
}

Widget _buildPaymentMethodDropdown({
  required PaymentMethod value,
  required ValueChanged<PaymentMethod?> onChanged,
}) {
  final methods =
      PaymentMethod.values.where((m) => m != PaymentMethod.credit).toList();
  return DropdownButtonFormField<PaymentMethod>(
    initialValue: value,
    isExpanded: true,
    dropdownColor: Colors.white,
    borderRadius: BorderRadius.circular(14),
    menuMaxHeight: 320,
    icon: const Icon(
      Icons.keyboard_arrow_down_rounded,
      color: PosColors.textSecondary,
    ),
    decoration: _poDropdownDecoration(
      labelText: tr('ပေးချေမှုနည်းလမ်း'),
      isDense: true,
    ),
    selectedItemBuilder: (context) => methods
        .map(
          (m) => Row(
            children: [
              Icon(_paymentMethodIcon(m), size: 18, color: PosColors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  m.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 13.5,
                  ),
                ),
              ),
            ],
          ),
        )
        .toList(),
    items: methods
        .map(
          (m) => DropdownMenuItem(
            value: m,
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: PosColors.surfaceMuted,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Icon(
                    _paymentMethodIcon(m),
                    size: 16,
                    color: m == value
                        ? PosColors.primary
                        : PosColors.textSecondary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    m.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight:
                          m == value ? FontWeight.w700 : FontWeight.w500,
                      color: PosColors.textPrimary,
                    ),
                  ),
                ),
                if (m == value)
                  const Icon(
                    Icons.check_rounded,
                    size: 18,
                    color: PosColors.primary,
                  ),
              ],
            ),
          ),
        )
        .toList(),
    onChanged: onChanged,
  );
}
