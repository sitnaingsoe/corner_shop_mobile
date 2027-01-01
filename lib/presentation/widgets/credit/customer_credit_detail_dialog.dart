part of '../credit_ledger_dialog.dart';

class CustomerCreditDetailDialog extends ConsumerWidget {
  const CustomerCreditDetailDialog({
    super.key,
    required this.customerId,
    required this.onRepay,
  });

  final String customerId;
  final Future<void> Function(Customer customer) onRepay;

  void _copy(BuildContext context, String text, String message) {
    Clipboard.setData(ClipboardData(text: text));
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: PosColors.primary,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  String _buildStatement({
    required Customer customer,
    required List<CreditLedgerEntry> entries,
    required bool english,
  }) {
    final buf = StringBuffer();
    buf.writeln(
      english
          ? '=== Customer Credit Statement ==='
          : '=== ဖောက်သည် အကြွေးစာရင်းရှင်းတမ်း ===',
    );
    buf.writeln('${english ? 'Customer' : 'ဖောက်သည်'}: ${customer.name}');
    if (customer.phone != null && customer.phone!.trim().isNotEmpty) {
      buf.writeln('${english ? 'Phone' : 'ဖုန်း'}: ${customer.phone!.trim()}');
    }
    buf.writeln(
      '${english ? 'Current Balance' : 'လက်ရှိအကြွေးကျန်'}: ${formatMmk(customer.creditBalance)}',
    );
    if (customer.creditLimit > 0) {
      buf.writeln(
        '${english ? 'Credit Limit' : 'အကြွေးကန့်သတ်ချက်'}: ${formatMmk(customer.creditLimit)}',
      );
    }
    if (entries.isNotEmpty) {
      buf.writeln('');
      buf.writeln(english ? 'Recent Transactions:' : 'နောက်ဆုံး မှတ်တမ်းများ:');
      for (final e in entries.take(12)) {
        final sign = e.increasesDebt ? '+' : '-';
        final inv = e.invoiceNumber != null ? ' (${e.invoiceNumber})' : '';
        buf.writeln(
          '- ${formatDateTime(e.createdAt)} · ${e.type.label}$inv: $sign${formatMmk(e.amount)} → ${formatMmk(e.balanceAfter)}',
        );
      }
    }
    return buf.toString().trim();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(creditNotifierProvider);
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    final s = _CreditStrings(english);
    final customer = state.customers
        .where((c) => c.id == customerId)
        .firstOrNull;
    if (customer == null) return const SizedBox.shrink();

    final entries = state.ledger
        .where((e) => e.customerId == customer.id)
        .toList();
    final hasDebt = customer.creditBalance > 0;
    final hasPhone =
        customer.phone != null && customer.phone!.trim().isNotEmpty;
    final ratio = customer.creditLimit > 0
        ? (customer.creditBalance / customer.creditLimit).clamp(0.0, 1.0)
        : null;

    return Dialog(
      key: Key('customer_credit_detail_${customer.id}'),
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      backgroundColor: PosColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580, maxHeight: 720),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(16, 14, 10, 12),
              decoration: const BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: (hasDebt ? PosColors.danger : PosColors.success)
                          .withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.person_outline,
                      color: hasDebt ? PosColors.danger : PosColors.success,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          customer.name,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (hasPhone)
                          Text(
                            customer.phone!.trim(),
                            style: const TextStyle(
                              fontSize: 12,
                              color: PosColors.textSecondary,
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: PosColors.border),
            Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: _CreditStatTile(
                          icon: Icons.account_balance_wallet_outlined,
                          label: english ? 'Balance Due' : 'လက်ရှိအကြွေးကျန်',
                          value: formatMmk(customer.creditBalance),
                          color: hasDebt ? PosColors.danger : PosColors.success,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: _CreditStatTile(
                          icon: Icons.speed_outlined,
                          label: english ? 'Credit Limit' : 'အကြွေးကန့်သတ်ချက်',
                          value: customer.creditLimit > 0
                              ? formatMmk(customer.creditLimit)
                              : s.noLimit,
                          color: PosColors.primary,
                        ),
                      ),
                    ],
                  ),
                  if (ratio != null) ...[
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: ratio,
                        minHeight: 7,
                        backgroundColor: PosColors.borderOf(context),
                        valueColor: AlwaysStoppedAnimation<Color>(
                          ratio >= 1.0
                              ? PosColors.danger
                              : ratio >= 0.75
                              ? PosColors.warning
                              : PosColors.success,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (hasDebt)
                        FilledButton.icon(
                          key: const Key('customer_detail_repay_button'),
                          onPressed: () => onRepay(customer),
                          icon: const Icon(Icons.payments_outlined, size: 16),
                          label: Text(english ? 'Record Repayment' : 'ငွေပြန်ဆပ်'),
                          style: FilledButton.styleFrom(
                            backgroundColor: PosColors.primary,
                          ),
                        ),
                      OutlinedButton.icon(
                        key: const Key('customer_copy_statement_button'),
                        onPressed: () => _copy(
                          context,
                          _buildStatement(
                            customer: customer,
                            entries: entries,
                            english: english,
                          ),
                          english
                              ? 'Customer statement copied to clipboard'
                              : 'အကြွေးစာရင်းရှင်းတမ်းကို Copy ကူးပြီးပါပြီ (Viber/Messenger တွင် Paste လုပ်နိုင်ပါသည်)',
                        ),
                        icon: const Icon(Icons.copy_outlined, size: 16),
                        label: Text(
                          english ? 'Copy Statement' : 'Statement Copy',
                        ),
                      ),
                      if (hasPhone)
                        OutlinedButton.icon(
                          onPressed: () => _copy(
                            context,
                            customer.phone!.trim(),
                            'ဖုန်းနံပါတ် (${customer.phone!.trim()}) Copy ကူးပြီးပါပြီ',
                          ),
                          icon: const Icon(Icons.phone_outlined, size: 16),
                          label: Text(english ? 'Copy Phone' : 'ဖုန်း Copy'),
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: PosColors.border),
            Flexible(
              child: entries.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          english
                              ? 'No credit transactions for this customer yet.'
                              : 'ဤဖောက်သည်အတွက် အကြွေးမှတ်တမ်း မရှိသေးပါ။',
                          style: const TextStyle(
                            color: PosColors.textSecondary,
                          ),
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(14),
                      itemCount: entries.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, index) => _LedgerEntryTile(
                        entry: entries[index],
                        strings: s,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
