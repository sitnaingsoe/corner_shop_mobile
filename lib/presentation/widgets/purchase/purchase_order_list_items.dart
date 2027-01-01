part of '../purchase_management_view.dart';

class _PoViewModeToggle extends StatelessWidget {
  const _PoViewModeToggle({required this.mode, required this.onChanged});

  final _PoViewMode mode;
  final ValueChanged<_PoViewMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: PosColors.surfaceMutedOf(context),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: PosColors.borderOf(context)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildSegment(
            key: const Key('po_view_compact'),
            selected: mode == _PoViewMode.compact,
            icon: Icons.table_rows_outlined,
            tooltip: tr('ကျစ်လစ်စွာကြည့်မည်'),
            onTap: () => onChanged(_PoViewMode.compact),
          ),
          _buildSegment(
            key: const Key('po_view_detailed'),
            selected: mode == _PoViewMode.detailed,
            icon: Icons.view_agenda_outlined,
            tooltip: tr('အသေးစိတ်ကြည့်မည်'),
            onTap: () => onChanged(_PoViewMode.detailed),
          ),
        ],
      ),
    );
  }

  Widget _buildSegment({
    required Key key,
    required bool selected,
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
  }) {
    return Tooltip(
      message: tooltip,
      child: InkWell(
        key: key,
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: selected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            boxShadow: selected ? PosShadows.card : null,
          ),
          child: Icon(
            icon,
            size: 18,
            color: selected ? PosColors.primary : PosColors.textSecondary,
          ),
        ),
      ),
    );
  }
}

class _PoTableHeader extends StatelessWidget {
  const _PoTableHeader();

  @override
  Widget build(BuildContext context) {
    const style = TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w700,
      color: PosColors.textSecondary,
    );
    return Container(
      padding: const EdgeInsets.fromLTRB(13, 8, 12, 8),
      decoration: BoxDecoration(
        color: PosColors.surfaceMutedOf(context),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
        border: Border.all(color: PosColors.borderOf(context)),
      ),
      child: const Row(
        children: [
          Expanded(child: Text('PO / Supplier', style: style)),
          SizedBox(width: 120, child: Text('အခြေအနေ', style: style)),
          SizedBox(width: 140, child: Text('တန်ဖိုး / AP', style: style)),
          SizedBox(width: 40),
        ],
      ),
    );
  }
}

class _CompactPurchaseOrderRow extends StatelessWidget {
  const _CompactPurchaseOrderRow({
    required this.order,
    required this.wide,
    required this.isFirst,
    required this.isLast,
    required this.expanded,
    required this.canManage,
    required this.canPay,
    required this.onToggleExpand,
    required this.onReceive,
    required this.onPayAp,
    required this.onPrintLabels,
    required this.onCancel,
  });

  final PurchaseOrder order;
  final bool wide;
  final bool isFirst;
  final bool isLast;
  final bool expanded;
  final bool canManage;
  final bool canPay;
  final VoidCallback onToggleExpand;
  final VoidCallback onReceive;
  final VoidCallback onPayAp;
  final VoidCallback onPrintLabels;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final statusColor = switch (order.status) {
      PurchaseOrderStatus.ordered => PosColors.primary,
      PurchaseOrderStatus.partiallyReceived => PosColors.warning,
      PurchaseOrderStatus.received => PosColors.success,
      PurchaseOrderStatus.cancelled => PosColors.textSecondary,
    };

    final totalOrderedQty = order.items.fold<double>(
      0,
      (sum, i) => sum + i.orderedQty,
    );
    final totalReceivedQty = order.items.fold<double>(
      0,
      (sum, i) => sum + i.receivedQty,
    );
    final receiveProgress = totalOrderedQty > 0
        ? (totalReceivedQty / totalOrderedQty).clamp(0.0, 1.0)
        : 0.0;

    final hasActions =
        (canManage && order.canReceive) ||
        (canPay && order.balanceDue > 0) ||
        order.receivedAmount > 0 ||
        (canManage && order.canCancel);

    final radius = BorderRadius.vertical(
      top: isFirst ? const Radius.circular(12) : Radius.zero,
      bottom: isLast ? const Radius.circular(12) : Radius.zero,
    );

    final subtitleText =
        '${order.supplierName} · ${order.items.length} မျိုး · ${formatDateTime(order.createdAt)}';

    final borderColor = PosColors.borderOf(context);
    return Container(
      key: Key('po_card_${order.poNumber}'),
      decoration: BoxDecoration(
        color: expanded
            ? PosColors.surfaceOf(context)
            : PosColors.cardOf(context),
        borderRadius: radius,
        border: Border(
          left: BorderSide(color: borderColor),
          right: BorderSide(color: borderColor),
          top: isFirst ? BorderSide(color: borderColor) : BorderSide.none,
          bottom: BorderSide(color: borderColor),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            key: Key('compact_po_row_${order.poNumber}'),
            onTap: onToggleExpand,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(width: 3, color: statusColor),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 9,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        order.poNumber,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w700,
                                          color: PosColors.textPrimary,
                                        ),
                                      ),
                                    ),
                                    if (!wide) ...[
                                      const SizedBox(width: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 2,
                                        ),
                                        decoration: BoxDecoration(
                                          color: statusColor.withValues(
                                            alpha: 0.12,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            5,
                                          ),
                                        ),
                                        child: Text(
                                          order.status.label,
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                            color: statusColor,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  subtitleText,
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
                          if (wide) ...[
                            SizedBox(
                              width: 120,
                              child: Padding(
                                padding: const EdgeInsets.only(right: 10),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 7,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: statusColor.withValues(
                                          alpha: 0.12,
                                        ),
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        order.status.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: statusColor,
                                        ),
                                      ),
                                    ),
                                    if (order.status !=
                                        PurchaseOrderStatus.cancelled) ...[
                                      const SizedBox(height: 4),
                                      ClipRRect(
                                        borderRadius: BorderRadius.circular(2),
                                        child: LinearProgressIndicator(
                                          value: receiveProgress,
                                          minHeight: 3,
                                          backgroundColor: PosColors.border,
                                          valueColor:
                                              AlwaysStoppedAnimation<Color>(
                                                statusColor,
                                              ),
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                            SizedBox(
                              width: 140,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    formatMmk(order.orderedTotalAmount),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w700,
                                      color: PosColors.textPrimary,
                                    ),
                                  ),
                                  if (order.balanceDue > 0)
                                    Text(
                                      'AP: ${formatMmk(order.balanceDue)}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w700,
                                        color: PosColors.danger,
                                      ),
                                    )
                                  else if (order.receivedAmount > 0)
                                    const Text(
                                      'ရှင်းပြီး',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: PosColors.success,
                                      ),
                                    ),
                                ],
                              ),
                            ),
                            SizedBox(
                              width: 40,
                              child: Icon(
                                expanded
                                    ? Icons.expand_less
                                    : Icons.expand_more,
                                size: 20,
                                color: PosColors.textMuted,
                              ),
                            ),
                          ] else ...[
                            const SizedBox(width: 8),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  formatMmk(order.orderedTotalAmount),
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: PosColors.textPrimary,
                                  ),
                                ),
                                if (order.balanceDue > 0)
                                  Text(
                                    'AP: ${formatMmk(order.balanceDue)}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: PosColors.danger,
                                    ),
                                  )
                                else if (order.receivedAmount > 0)
                                  const Text(
                                    'ရှင်းပြီး',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: PosColors.success,
                                    ),
                                  ),
                              ],
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              expanded ? Icons.expand_less : Icons.expand_more,
                              size: 18,
                              color: PosColors.textMuted,
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedCrossFade(
            firstChild: const SizedBox.shrink(),
            secondChild: Container(
              key: Key('compact_po_details_${order.poNumber}'),
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              decoration: BoxDecoration(
                color: PosColors.surfaceOf(context),
                border: Border(top: BorderSide(color: borderColor)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ...order.items.map(
                    (item) => Container(
                      margin: const EdgeInsets.only(bottom: 5),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 7,
                      ),
                      decoration: BoxDecoration(
                        color: PosColors.cardOf(context),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: borderColor),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              item.productName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: PosColors.textPrimary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            item.conversionToBase > 1
                                ? '${formatQty(item.receivedQty)}/${formatQty(item.orderedQty)} ${item.unitName} (×${formatQty(item.conversionToBase)})'
                                : '${formatQty(item.receivedQty)}/${formatQty(item.orderedQty)} ${item.unitName}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: PosColors.isDark(context)
                                  ? PosColors.darkPrimary
                                  : PosColors.primaryDark,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            '${formatMmk(item.unitCost)}/${item.unitName}',
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: PosColors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      Text(
                        'စုစုပေါင်း: ${formatMmk(order.orderedTotalAmount)}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: PosColors.textPrimary,
                        ),
                      ),
                      if (order.receivedAmount > 0 &&
                          order.receivedAmount != order.orderedTotalAmount)
                        Text(
                          'လက်ခံ: ${formatMmk(order.receivedAmount)}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: PosColors.textSecondary,
                          ),
                        ),
                      if (order.paidAmount > 0)
                        Text(
                          'ပေးပြီး: ${formatMmk(order.paidAmount)}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: PosColors.success,
                          ),
                        ),
                      if (order.receivedAmount > 0)
                        Text(
                          'ပေးရန်ကျန် (AP): ${formatMmk(order.balanceDue)}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: order.balanceDue > 0
                                ? PosColors.danger
                                : PosColors.success,
                          ),
                        ),
                    ],
                  ),
                  if (hasActions) ...[
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        if (canManage && order.canReceive)
                          FilledButton.tonalIcon(
                            key: Key('receive_po_${order.poNumber}'),
                            onPressed: onReceive,
                            icon: const Icon(
                              Icons.move_to_inbox_outlined,
                              size: 16,
                            ),
                            label: const Text('ကုန်အဝင်လက်ခံ'),
                            style: _compactTonalActionStyle,
                          ),
                        if (canPay && order.balanceDue > 0)
                          FilledButton.icon(
                            key: Key('pay_po_${order.poNumber}'),
                            onPressed: onPayAp,
                            icon: const Icon(Icons.payments_outlined, size: 16),
                            label: const Text('AP ငွေချေ'),
                            style: _compactDangerActionStyle,
                          ),
                        if (order.receivedAmount > 0)
                          OutlinedButton.icon(
                            key: Key('print_po_labels_${order.poNumber}'),
                            onPressed: onPrintLabels,
                            icon: const Icon(Icons.qr_code_2, size: 16),
                            label: const Text('Barcode ထုတ်'),
                            style: _compactOutlinedActionStyle,
                          ),
                        if (canManage && order.canCancel)
                          TextButton(
                            onPressed: onCancel,
                            style: TextButton.styleFrom(
                              foregroundColor: PosColors.danger,
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              minimumSize: const Size(0, 34),
                              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              textStyle: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            child: const Text('ပယ်ဖျက်'),
                          ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
            crossFadeState: expanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 160),
          ),
        ],
      ),
    );
  }
}

class _PurchaseOrderCard extends StatelessWidget {
  const _PurchaseOrderCard({
    required this.order,
    required this.canManage,
    required this.canPay,
    required this.onReceive,
    required this.onPayAp,
    required this.onPrintLabels,
    required this.onCancel,
  });

  final PurchaseOrder order;
  final bool canManage;
  final bool canPay;
  final VoidCallback onReceive;
  final VoidCallback onPayAp;
  final VoidCallback onPrintLabels;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final statusColor = switch (order.status) {
      PurchaseOrderStatus.ordered => PosColors.primary,
      PurchaseOrderStatus.partiallyReceived => PosColors.warning,
      PurchaseOrderStatus.received => PosColors.success,
      PurchaseOrderStatus.cancelled => PosColors.textSecondary,
    };

    final isOpen = order.canReceive;
    final hasActions =
        (canManage && order.canReceive) ||
        (canPay && order.balanceDue > 0) ||
        order.receivedAmount > 0 ||
        (canManage && order.canCancel);

    return Container(
      key: Key('po_card_${order.poNumber}'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isOpen ? statusColor.withValues(alpha: 0.4) : PosColors.border,
        ),
        boxShadow: PosShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  order.poNumber,
                  style: const TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w800,
                    color: PosColors.textPrimary,
                    height: 1.3,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  order.status.label,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 5,
            children: [
              _InfoPill(
                icon: Icons.local_shipping_outlined,
                text: order.supplierName,
              ),
              _InfoPill(
                icon: Icons.schedule_rounded,
                text: formatDateTime(order.createdAt),
              ),
            ],
          ),
          const SizedBox(height: 10),
          ...order.items.map(
            (item) => Container(
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: PosColors.surface,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: PosColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.productName,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: PosColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      _InfoPill(
                        icon: Icons.inventory_2_outlined,
                        text: item.conversionToBase > 1
                            ? '${formatQty(item.receivedQty)}/${formatQty(item.orderedQty)} ${item.unitName} (= ${formatQty((item.receivedQty > 0 ? item.receivedQty : item.orderedQty) * item.conversionToBase)} လက်လီယူနစ်)'
                            : '${formatQty(item.receivedQty)}/${formatQty(item.orderedQty)} ${item.unitName}',
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          '${formatMmk(item.unitCost)} / ${item.unitName}',
                          textAlign: TextAlign.right,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: PosColors.textSecondary,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 2),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: PosColors.surface,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Wrap(
              spacing: 12,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'အော်ဒါတန်ဖိုး: ${formatMmk(order.orderedTotalAmount)}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: PosColors.textPrimary,
                  ),
                ),
                if (order.receivedAmount > 0)
                  Text(
                    'လက်ခံ: ${formatMmk(order.receivedAmount)}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: PosColors.textSecondary,
                    ),
                  ),
                if (order.receivedAmount > 0)
                  Text(
                    'ပေးပြီး: ${formatMmk(order.paidAmount)}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: PosColors.success,
                    ),
                  ),
                if (order.receivedAmount > 0)
                  Text(
                    'ပေးရန်ကျန် (AP): ${formatMmk(order.balanceDue)}',
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: order.balanceDue > 0
                          ? PosColors.danger
                          : PosColors.success,
                    ),
                  ),
              ],
            ),
          ),
          if (hasActions) ...[
            const SizedBox(height: 10),
            const Divider(height: 1, color: PosColors.border),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              alignment: WrapAlignment.end,
              children: [
                if (canManage && order.canReceive)
                  FilledButton.tonalIcon(
                    key: Key('receive_po_${order.poNumber}'),
                    onPressed: onReceive,
                    icon: const Icon(Icons.move_to_inbox_outlined, size: 16),
                    label: const Text('ကုန်အဝင်လက်ခံ'),
                    style: _compactTonalActionStyle,
                  ),
                if (canPay && order.balanceDue > 0)
                  FilledButton.icon(
                    key: Key('pay_po_${order.poNumber}'),
                    onPressed: onPayAp,
                    icon: const Icon(Icons.payments_outlined, size: 16),
                    label: const Text('AP ငွေချေ'),
                    style: _compactDangerActionStyle,
                  ),
                if (order.receivedAmount > 0)
                  OutlinedButton.icon(
                    key: Key('print_po_labels_${order.poNumber}'),
                    onPressed: onPrintLabels,
                    icon: const Icon(Icons.qr_code_2, size: 16),
                    label: const Text('Barcode ထုတ်'),
                    style: _compactOutlinedActionStyle,
                  ),
                if (canManage && order.canCancel)
                  TextButton(
                    onPressed: onCancel,
                    style: TextButton.styleFrom(
                      foregroundColor: PosColors.danger,
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 10,
                      ),
                      minimumSize: const Size(0, 36),
                      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      textStyle: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    child: const Text('ပယ်ဖျက်'),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
