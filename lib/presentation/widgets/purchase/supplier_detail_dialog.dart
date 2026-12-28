part of '../purchase_management_view.dart';

class SupplierDetailDialog extends ConsumerStatefulWidget {
  const SupplierDetailDialog({
    super.key,
    required this.supplierId,
    required this.canManage,
    required this.canPay,
    required this.onEdit,
    required this.onPay,
    required this.onCreatePo,
  });

  final String supplierId;
  final bool canManage;
  final bool canPay;
  final void Function(Supplier supplier) onEdit;
  final Future<void> Function(Supplier supplier, {PurchaseOrder? order}) onPay;
  final Future<void> Function(Supplier supplier) onCreatePo;

  @override
  ConsumerState<SupplierDetailDialog> createState() =>
      _SupplierDetailDialogState();
}

class _SupplierDetailDialogState extends ConsumerState<SupplierDetailDialog> {
  int _tabIndex = 0;

  void _copyToClipboard(String text, String toastMessage) {
    Clipboard.setData(ClipboardData(text: text));
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(toastMessage),
        backgroundColor: PosColors.primary,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  String _buildStatementText({
    required Supplier supplier,
    required List<PurchaseOrder> orders,
    required List<SupplierLedgerEntry> ledger,
    required int totalPurchased,
    required int totalPaid,
    required bool english,
  }) {
    final buf = StringBuffer();
    buf.writeln(
      english
          ? '=== Supplier AP Statement ==='
          : '=== Supplier ပေးရန်ကျန် (AP) စာရင်းရှင်းတမ်း ===',
    );
    buf.writeln('${english ? 'Supplier' : 'Supplier'}: ${supplier.name}');
    if (supplier.phone != null && supplier.phone!.trim().isNotEmpty) {
      buf.writeln('${english ? 'Phone' : 'ဖုန်း'}: ${supplier.phone!.trim()}');
    }
    if (supplier.paymentTermDays > 0) {
      buf.writeln(
        '${english ? 'Credit Term' : 'ငွေချေရက်'}: ${supplier.paymentTermDays} ${english ? 'days' : 'ရက်'}',
      );
    }
    buf.writeln(
      '${english ? 'Total Purchased' : 'စုစုပေါင်းအဝယ်'}: ${formatMmk(totalPurchased)}',
    );
    buf.writeln(
      '${english ? 'Total Paid' : 'ပေးပြီးငွေ'}: ${formatMmk(totalPaid)}',
    );
    buf.writeln(
      '${english ? 'Balance Due (AP)' : 'လက်ရှိပေးရန်ကျန် (AP)'}: ${formatMmk(supplier.payableBalance)}',
    );
    final unpaid = orders.where((o) => o.balanceDue > 0).toList();
    if (unpaid.isNotEmpty) {
      buf.writeln('');
      buf.writeln(english ? 'Unpaid POs:' : 'ပေးရန်ကျန် PO များ:');
      for (final po in unpaid) {
        final overdue = po.overdueDaysForTerm(supplier.paymentTermDays);
        final overdueText = overdue > 0
            ? (english ? ' [Overdue ${overdue}d]' : ' [ရက်လွန် $overdue ရက်]')
            : '';
        buf.writeln(
          '- ${po.poNumber} (${formatDateTime(po.payableReferenceDate)}): ${formatMmk(po.balanceDue)}$overdueText',
        );
      }
    }
    if (ledger.isNotEmpty) {
      buf.writeln('');
      buf.writeln(english ? 'Recent AP Entries:' : 'နောက်ဆုံး AP မှတ်တမ်းများ:');
      for (final entry in ledger.take(10)) {
        final sign = entry.increasesPayable ? '+' : '-';
        final poRef = entry.poNumber != null ? ' (${entry.poNumber})' : '';
        buf.writeln(
          '- ${formatDateTime(entry.createdAt)} · ${entry.type.label}$poRef: $sign${formatMmk(entry.amount)} → ${formatMmk(entry.balanceAfter)}',
        );
      }
    }
    return buf.toString().trim();
  }

  Future<void> _openReceivePo(PurchaseOrder po) async {
    final res = await showDialog<({PurchaseOrder order, int updatedCostCount})>(
      context: context,
      builder: (_) => ReceivePurchaseOrderDialog(order: po),
    );
    if (!mounted || res == null) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${res.order.poNumber} ကုန်အဝင်လက်ခံပြီးပါပြီ'),
        backgroundColor: PosColors.primary,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    final state = ref.watch(purchaseNotifierProvider);
    final supplier = state.suppliers
        .where((s) => s.id == widget.supplierId)
        .firstOrNull;
    if (supplier == null) {
      return const SizedBox.shrink();
    }

    final orders = state.ordersForSupplier(supplier.id);
    final ledger = state.ledgerForSupplier(supplier.id);
    final totalPurchased = orders.fold<int>(
      0,
      (sum, o) => sum + o.receivedAmount,
    );
    final totalPaid = orders.fold<int>(0, (sum, o) => sum + o.paidAmount);
    final overdueDays = state.maxOverdueDaysForSupplier(supplier);
    final overdueAmount = state.overdueAmountForSupplier(supplier);
    final hasPhone =
        supplier.phone != null && supplier.phone!.trim().isNotEmpty;

    return Dialog(
      key: Key('supplier_detail_dialog_${supplier.id}'),
      insetPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 20),
      backgroundColor: PosColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 640, maxHeight: 760),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _PoModalHeader(
              icon: Icons.storefront_outlined,
              title: supplier.name,
              subtitle: [
                if (hasPhone) supplier.phone!.trim(),
                if (supplier.paymentTermDays > 0)
                  english
                      ? 'Term: ${supplier.paymentTermDays} days'
                      : 'ငွေချေရက်: ${supplier.paymentTermDays} ရက်',
                if (supplier.address != null &&
                    supplier.address!.trim().isNotEmpty)
                  supplier.address!.trim(),
              ].join(' · '),
              onClose: () => Navigator.of(context).pop(),
            ),
            const Divider(height: 1, color: PosColors.border),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _PoSummaryChip(
                        label: english ? 'Purchased' : 'စုစုပေါင်းအဝယ်',
                        value: formatMmk(totalPurchased),
                        backgroundColor: PosColors.surfaceMuted,
                      ),
                      _PoSummaryChip(
                        label: english ? 'Paid' : 'ပေးပြီးငွေ',
                        value: formatMmk(totalPaid),
                        valueColor: PosColors.success,
                        backgroundColor: PosColors.success.withValues(
                          alpha: 0.08,
                        ),
                      ),
                      _PoSummaryChip(
                        label: english ? 'AP Due' : 'ပေးရန်ကျန် (AP)',
                        value: formatMmk(supplier.payableBalance),
                        valueColor: supplier.hasPayable
                            ? PosColors.danger
                            : PosColors.success,
                        backgroundColor:
                            (supplier.hasPayable
                                    ? PosColors.danger
                                    : PosColors.success)
                                .withValues(alpha: 0.08),
                      ),
                      if (overdueAmount > 0)
                        _PoSummaryChip(
                          label: english
                              ? 'Overdue (${overdueDays}d)'
                              : 'ရက်လွန် ($overdueDays ရက်)',
                          value: formatMmk(overdueAmount),
                          valueColor: PosColors.danger,
                          backgroundColor: PosColors.danger.withValues(
                            alpha: 0.14,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      if (widget.canPay && supplier.hasPayable)
                        FilledButton.icon(
                          key: const Key('supplier_detail_pay_button'),
                          onPressed: () => widget.onPay(supplier),
                          icon: const Icon(Icons.payments_outlined, size: 16),
                          label: Text(english ? 'Pay AP' : 'ငွေပေးချေ'),
                          style: FilledButton.styleFrom(
                            backgroundColor: PosColors.primary,
                          ),
                        ),
                      if (widget.canManage)
                        OutlinedButton.icon(
                          key: const Key('supplier_detail_create_po_button'),
                          onPressed: () => widget.onCreatePo(supplier),
                          icon: const Icon(
                            Icons.add_shopping_cart_outlined,
                            size: 16,
                          ),
                          label: Text(english ? 'New PO' : 'PO အသစ်'),
                        ),
                      OutlinedButton.icon(
                        key: const Key('supplier_detail_copy_statement_button'),
                        onPressed: () => _copyToClipboard(
                          _buildStatementText(
                            supplier: supplier,
                            orders: orders,
                            ledger: ledger,
                            totalPurchased: totalPurchased,
                            totalPaid: totalPaid,
                            english: english,
                          ),
                          english
                              ? 'Supplier statement copied to clipboard'
                              : 'စာရင်းရှင်းတမ်းကို Copy ကူးပြီးပါပြီ (Viber/Messenger တွင် Paste လုပ်နိုင်ပါသည်)',
                        ),
                        icon: const Icon(Icons.copy_outlined, size: 16),
                        label: Text(
                          english ? 'Copy Statement' : 'Statement Copy',
                        ),
                      ),
                      if (hasPhone)
                        OutlinedButton.icon(
                          onPressed: () => _copyToClipboard(
                            supplier.phone!.trim(),
                            'ဖုန်းနံပါတ် (${supplier.phone!.trim()}) Copy ကူးပြီးပါပြီ',
                          ),
                          icon: const Icon(Icons.phone_outlined, size: 16),
                          label: Text(english ? 'Copy Phone' : 'ဖုန်း Copy'),
                        ),
                      if (widget.canManage)
                        TextButton.icon(
                          onPressed: () => widget.onEdit(supplier),
                          icon: const Icon(Icons.edit_outlined, size: 16),
                          label: Text(english ? 'Edit' : 'ပြင်ဆင်'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  PosPillTabBar(
                    tabs: [
                      PosPillTab(
                        key: const Key('supplier_detail_tab_pos'),
                        icon: Icons.shopping_cart_checkout,
                        label: english
                            ? 'POs (${orders.length})'
                            : 'အဝယ်အော်ဒါ (${orders.length})',
                        selected: _tabIndex == 0,
                        onTap: () => setState(() => _tabIndex = 0),
                      ),
                      PosPillTab(
                        key: const Key('supplier_detail_tab_ledger'),
                        icon: Icons.receipt_long_outlined,
                        label: english
                            ? 'AP Statement (${ledger.length})'
                            : 'AP မှတ်တမ်း (${ledger.length})',
                        selected: _tabIndex == 1,
                        onTap: () => setState(() => _tabIndex = 1),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const Divider(height: 1, color: PosColors.border),
            Flexible(
              child: _tabIndex == 0
                  ? orders.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                english
                                    ? 'No purchase orders for this supplier yet.'
                                    : 'ဤ Supplier အတွက် PO မှတ်တမ်း မရှိသေးပါ။',
                                style: const TextStyle(
                                  color: PosColors.textSecondary,
                                ),
                              ),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(14),
                            itemCount: orders.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, index) {
                              final po = orders[index];
                              final overdue = po.overdueDaysForTerm(
                                supplier.paymentTermDays,
                              );
                              final dueDate = po.dueDateForTerm(
                                supplier.paymentTermDays,
                              );
                              return Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: overdue > 0
                                        ? PosColors.danger.withValues(
                                            alpha: 0.45,
                                          )
                                        : PosColors.border,
                                  ),
                                ),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            po.poNumber,
                                            style: const TextStyle(
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w800,
                                            ),
                                          ),
                                        ),
                                        if (overdue > 0) ...[
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 7,
                                              vertical: 3,
                                            ),
                                            decoration: BoxDecoration(
                                              color: PosColors.danger
                                                  .withValues(alpha: 0.12),
                                              borderRadius:
                                                  BorderRadius.circular(6),
                                            ),
                                            child: Text(
                                              english
                                                  ? 'Overdue ${overdue}d'
                                                  : 'ရက်လွန် $overdue ရက်',
                                              style: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                color: PosColors.danger,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                        ],
                                        Text(
                                          po.status.label,
                                          style: const TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w700,
                                            color: PosColors.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 4,
                                      children: [
                                        _InfoPill(
                                          icon: Icons.calendar_today_outlined,
                                          text: formatDateTime(po.createdAt),
                                        ),
                                        if (dueDate != null)
                                          _InfoPill(
                                            icon: Icons.event_outlined,
                                            text:
                                                '${english ? 'Due' : 'ချေရက်'}: ${dueDate.day}/${dueDate.month}/${dueDate.year}',
                                          ),
                                        _InfoPill(
                                          icon: Icons.payments_outlined,
                                          text:
                                              '${english ? 'Due' : 'ကျန်'}: ${formatMmk(po.balanceDue)}',
                                        ),
                                      ],
                                    ),
                                    if ((widget.canManage && po.canReceive) ||
                                        (widget.canPay &&
                                            po.balanceDue > 0)) ...[
                                      const SizedBox(height: 8),
                                      Wrap(
                                        spacing: 8,
                                        runSpacing: 6,
                                        children: [
                                          if (widget.canManage && po.canReceive)
                                            FilledButton.tonalIcon(
                                              onPressed: () =>
                                                  _openReceivePo(po),
                                              icon: const Icon(
                                                Icons.inventory_outlined,
                                                size: 15,
                                              ),
                                              label: Text(
                                                english
                                                    ? 'Receive'
                                                    : 'ကုန်လက်ခံ',
                                              ),
                                            ),
                                          if (widget.canPay &&
                                              po.balanceDue > 0)
                                            FilledButton.icon(
                                              onPressed: () => widget.onPay(
                                                supplier,
                                                order: po,
                                              ),
                                              icon: const Icon(
                                                Icons.payments_outlined,
                                                size: 15,
                                              ),
                                              label: Text(
                                                english
                                                    ? 'Pay this PO'
                                                    : 'ဤ PO ပေးချေ',
                                              ),
                                              style: FilledButton.styleFrom(
                                                backgroundColor:
                                                    PosColors.primary,
                                              ),
                                            ),
                                        ],
                                      ),
                                    ],
                                  ],
                                ),
                              );
                            },
                          )
                  : ledger.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          english
                              ? 'No AP ledger entries for this supplier yet.'
                              : 'ဤ Supplier အတွက် AP မှတ်တမ်း မရှိသေးပါ။',
                          style: const TextStyle(
                            color: PosColors.textSecondary,
                          ),
                        ),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.all(14),
                      itemCount: ledger.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (_, index) =>
                          _LedgerEntryTile(entry: ledger[index]),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
