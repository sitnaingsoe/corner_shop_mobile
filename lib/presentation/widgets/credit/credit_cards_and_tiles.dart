part of '../credit_ledger_dialog.dart';

class _CreditStrings {
  const _CreditStrings(this.en);

  final bool en;

  String get title => en ? 'Credit' : 'အကြွေး';

  String subtitle(String total, int count) => en
      ? 'Total Receivable: $total • $count customers'
      : 'စုစုပေါင်း ရရန်ရှိငွေ: $total • $count ဦး';

  String count(int n) => en ? '$n' : '$n ဦး';

  String get addCustomer => en ? 'New Customer' : 'ဖောက်သည်အသစ်';
  String get statReceivable => en ? 'Receivable' : 'ရရန်ရှိငွေ';
  String get statIndebted => en ? 'In Debt' : 'အကြွေးရှိသူ';

  String get customersTab => en ? 'Customers' : 'ဖောက်သည်';

  String ledgerTab(int n) => en ? 'Ledger ($n)' : 'မှတ်တမ်း ($n)';

  String get searchHint => en
      ? 'Search customer name or phone...'
      : 'ဖောက်သည်အမည် သို့မဟုတ် ဖုန်းနံပါတ် ရှာပါ...';

  String get filterIndebted => en ? 'In debt only' : 'အကြွေးကျန်သာ';

  String get noMatchingCustomers =>
      en ? 'No matching customers.' : 'ကိုက်ညီသော ဖောက်သည် မတွေ့ပါ။';

  String get noPhone => en ? 'No phone' : 'ဖုန်းမရှိ';
  String get noLimit => en ? 'No limit' : 'ကန့်သတ်မထား';
  String get outstanding => en ? 'Outstanding' : 'အကြွေးကျန်';
  String get paid => en ? 'Paid' : 'ရှင်းပြီး';

  String outstandingBalance(String amount) =>
      en ? 'Outstanding: $amount' : 'အကြွေးကျန်: $amount';

  String get paidZero => en ? 'Paid (0 MMK)' : 'ကြွေးရှင်းပြီး (0 ကျပ်)';
  String get ledgerAction => en ? 'Ledger' : 'မှတ်တမ်း';
  String get repayAction => en ? 'Repay' : 'အကြွေးဆပ်မည်';
  String get deleteAction => en ? 'Delete' : 'ဖျက်မည်';
  String get deleteCustomerTitle => en ? 'Delete customer?' : 'ဖောက်သည် ဖျက်မလား?';
  String deleteCustomerBody(String name) => en
      ? 'Delete "$name"? Past receipts and credit history will be kept.'
      : '"$name" ကို စာရင်းမှ ဖျက်မည်လား? ယခင်ပြေစာနှင့် အကြွေးမှတ်တမ်းများ မပျက်ပါ။';
  String cannotDeleteIndebted(String name, String debt) => en
      ? '"$name" still owes $debt. Clear the outstanding balance before deleting.'
      : '"$name" တွင် အကြွေးကျန် $debt ရှိနေသဖြင့် ဖျက်၍ မရပါ။ အကြွေးအရင် ရှင်းလင်းပေးပါ။';
  String deletedCustomer(String name) =>
      en ? 'Deleted "$name".' : '"$name" ကို ဖျက်ပြီးပါပြီ။';
  String get deleteFailed =>
      en ? 'Could not delete customer.' : 'ဖောက်သည် ဖျက်၍ မရပါ။';

  String selectedCustomer(String name) =>
      en ? 'Customer: $name' : 'ဖောက်သည်: $name';

  String get noLedgerInRange => en
      ? 'No credit records in the selected dates.'
      : 'ရွေးထားသော ရက်အတွင်း အကြွေးမှတ်တမ်း မရှိပါ။';

  String get noLedger => en
      ? 'No credit / repayment records yet.'
      : 'အကြွေး မှတ်တမ်း မရှိသေးပါ။';

  String balanceAfter(String amount) =>
      en ? 'Balance $amount' : 'ကျန် $amount';

  String typeLabel(CreditTransactionType type) {
    if (!en) return type.label;
    return switch (type) {
      CreditTransactionType.creditSale => 'Credit Sale',
      CreditTransactionType.repayment => 'Repayment',
      CreditTransactionType.voidReversal => 'Void / Refund',
    };
  }

  String paymentLabel(PaymentMethod method) {
    if (!en) return method.label;
    return switch (method) {
      PaymentMethod.cash => 'Cash',
      PaymentMethod.mobileWallet => 'Mobile Wallet (KBZ/Wave)',
      PaymentMethod.card => 'Card',
      PaymentMethod.bankTransfer => 'Bank Transfer',
      PaymentMethod.credit => 'Credit',
    };
  }
}

class _CreditStatTile extends StatelessWidget {
  const _CreditStatTile({
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.18)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w600,
                    color: PosColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CustomerCreditCard extends StatelessWidget {
  const _CustomerCreditCard({
    required this.customer,
    required this.strings,
    required this.onRepay,
    required this.onLedger,
    this.onTap,
    this.canDelete = false,
    this.onDelete,
  });

  final Customer customer;
  final _CreditStrings strings;
  final VoidCallback onRepay;
  final VoidCallback onLedger;
  final VoidCallback? onTap;
  final bool canDelete;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final c = customer;
    final s = strings;
    final hasDebt = c.creditBalance > 0;
    final accent = hasDebt ? PosColors.danger : PosColors.success;
    final initial = c.name.trim().isEmpty
        ? '?'
        : c.name.trim().substring(0, 1).toUpperCase();
    final ratio = c.creditLimit > 0
        ? (c.creditBalance / c.creditLimit).clamp(0.0, 1.0)
        : null;

    final hasPhone = (c.phone ?? '').trim().isNotEmpty;
    final subtitleParts = <String>[
      if (hasPhone) c.phone!.trim() else s.noPhone,
      if (c.creditLimit > 0) formatMmk(c.creditLimit),
    ];

    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: Key('customer_credit_card_${c.id}'),
        onTap: onTap,
        child: Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: hasDebt
                  ? PosColors.danger.withValues(alpha: 0.28)
                  : PosColors.border,
            ),
            boxShadow: PosShadows.subtle,
          ),
          clipBehavior: Clip.antiAlias,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(width: 3.5, color: accent),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 10, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.12),
                                shape: BoxShape.circle,
                              ),
                              child: Text(
                                initial,
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w800,
                                  color: accent,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    c.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w700,
                                      color: PosColors.textPrimary,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    subtitleParts.join(' • '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: PosColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  hasDebt
                                      ? formatMmk(c.creditBalance)
                                      : formatMmk(0),
                                  style: TextStyle(
                                    fontSize: 14.5,
                                    fontWeight: FontWeight.w800,
                                    color: accent,
                                  ),
                                ),
                                Text(
                                  hasDebt ? s.outstanding : s.paid,
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w600,
                                    color: accent,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                        if (hasDebt && ratio != null) ...[
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: ratio,
                              minHeight: 4,
                              backgroundColor: PosColors.border,
                              color: ratio >= 0.8
                                  ? PosColors.danger
                                  : PosColors.primary,
                            ),
                          ),
                        ],
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            if (canDelete && onDelete != null)
                              IconButton(
                                key: Key('delete_customer_${c.id}'),
                                tooltip: s.deleteAction,
                                visualDensity: VisualDensity.compact,
                                onPressed: onDelete,
                                icon: const Icon(
                                  Icons.delete_outline,
                                  size: 18,
                                  color: PosColors.danger,
                                ),
                              ),
                            const Spacer(),
                            TextButton(
                              key: Key('ledger_customer_${c.id}'),
                              onPressed: onLedger,
                              style: TextButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                              ),
                              child: Text(s.ledgerAction),
                            ),
                            if (hasDebt) ...[
                              const SizedBox(width: 4),
                              FilledButton.icon(
                                key: Key('repay_customer_${c.id}'),
                                onPressed: onRepay,
                                style: FilledButton.styleFrom(
                                  backgroundColor: PosColors.primary,
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.payments_outlined,
                                  size: 15,
                                ),
                                label: Text(s.repayAction),
                              ),
                            ],
                          ],
                        ),
                      ],
                    ),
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

class _LedgerEntryTile extends StatelessWidget {
  const _LedgerEntryTile({required this.entry, required this.strings});

  final CreditLedgerEntry entry;
  final _CreditStrings strings;

  @override
  Widget build(BuildContext context) {
    final s = strings;
    final isIncrease = entry.increasesDebt;
    final color = isIncrease ? PosColors.danger : PosColors.success;
    final sign = isIncrease ? '+' : '-';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: PosColors.border),
        boxShadow: PosShadows.card,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(
              isIncrease
                  ? Icons.arrow_upward_rounded
                  : Icons.arrow_downward_rounded,
              size: 18,
              color: color,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        entry.customerName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: PosColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        s.typeLabel(entry.type),
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: color,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  '${formatDateTime(entry.createdAt)} • ${entry.actorName}'
                  '${entry.invoiceNumber != null ? ' • ${entry.invoiceNumber}' : ''}'
                  '${entry.paymentMethod != null ? ' • ${s.paymentLabel(entry.paymentMethod!)}' : ''}'
                  '${entry.referenceNo != null ? ' (${entry.referenceNo})' : ''}'
                  '${entry.note != null ? ' • ${entry.note}' : ''}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: PosColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                '$sign${formatMmk(entry.amount)}',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
              Text(
                s.balanceAfter(formatMmk(entry.balanceAfter)),
                style: const TextStyle(
                  fontSize: 11.5,
                  color: PosColors.textSecondary,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
