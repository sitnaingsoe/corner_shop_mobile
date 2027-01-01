part of '../inventory_screen.dart';

class _StockViewModeToggle extends StatelessWidget {
  const _StockViewModeToggle({
    required this.mode,
    required this.english,
    required this.onChanged,
  });

  final _StockViewMode mode;
  final bool english;
  final ValueChanged<_StockViewMode> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        color: PosColors.surfaceMuted,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: PosColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildSegment(
            key: const Key('inv_view_compact'),
            selected: mode == _StockViewMode.compact,
            icon: Icons.table_rows_outlined,
            tooltip: english ? 'Compact view' : 'ကျစ်လစ်စွာကြည့်မည်',
            onTap: () => onChanged(_StockViewMode.compact),
          ),
          _buildSegment(
            key: const Key('inv_view_detailed'),
            selected: mode == _StockViewMode.detailed,
            icon: Icons.view_agenda_outlined,
            tooltip: english ? 'Detailed view' : 'အသေးစိတ်ကြည့်မည်',
            onTap: () => onChanged(_StockViewMode.detailed),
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

class _StockTableHeader extends StatelessWidget {
  const _StockTableHeader({
    required this.english,
    required this.canViewCost,
    this.canManage = true,
    this.compact = false,
  });

  final bool english;
  final bool canViewCost;
  final bool canManage;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    const headerStyle = TextStyle(
      fontSize: 11,
      fontWeight: FontWeight.w700,
      letterSpacing: 0.4,
      color: PosColors.textSecondary,
    );
    if (compact) {
      return Container(
        padding: const EdgeInsets.fromLTRB(13, 10, 12, 10),
        decoration: BoxDecoration(
          color: PosColors.surfaceMuted,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(12)),
          border: Border.all(color: PosColors.border),
        ),
        child: Row(
          children: [
            const SizedBox(width: 50),
            Expanded(
              child: Text(
                english ? 'PRODUCT' : 'ပစ္စည်း',
                style: headerStyle,
              ),
            ),
            if (canViewCost)
              SizedBox(
                width: 96,
                child: Text(
                  english ? 'COST' : 'အရင်း',
                  style: headerStyle,
                ),
              ),
            SizedBox(
              width: 108,
              child: Text(
                english ? 'STATUS' : 'အခြေအနေ',
                style: headerStyle,
              ),
            ),
            SizedBox(
              width: 88,
              child: Text(
                english ? 'ON HAND' : 'လက်ကျန်',
                textAlign: TextAlign.right,
                style: headerStyle,
              ),
            ),
            if (canViewCost)
              SizedBox(
                width: 104,
                child: Text(
                  english ? 'VALUE' : 'တန်ဖိုး',
                  textAlign: TextAlign.right,
                  style: headerStyle,
                ),
              ),
            const SizedBox(width: 40),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(13, 8, 13, 10),
      child: Row(
        children: [
          const SizedBox(width: 60),
          Expanded(
            child: Text(english ? 'Product' : 'ပစ္စည်း', style: headerStyle),
          ),
          SizedBox(
            width: 100,
            child: Text(
              english ? 'Quantity' : 'အရေအတွက်',
              style: headerStyle,
            ),
          ),
          SizedBox(
            width: 110,
            child: Text(english ? 'Status' : 'အခြေအနေ', style: headerStyle),
          ),
          if (canViewCost)
            SizedBox(
              width: 100,
              child: Text(english ? 'Cost' : 'အရင်း', style: headerStyle),
            ),
          const SizedBox(width: 48),
        ],
      ),
    );
  }
}

enum _StockAction {
  edit,
  log,
  photo,
  barcode,
  variant,
  adjust,
  archive,
  restore,
  delete,
}

class _StockTableFooter extends StatelessWidget {
  const _StockTableFooter({
    required this.count,
    required this.totalValue,
    required this.canViewCost,
    required this.english,
  });

  final int count;
  final int totalValue;
  final bool canViewCost;
  final bool english;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: const BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(12)),
        border: Border(
          left: BorderSide(color: PosColors.border),
          right: BorderSide(color: PosColors.border),
          bottom: BorderSide(color: PosColors.border),
        ),
      ),
      child: Row(
        children: [
          Text(
            english ? '$count products' : 'ပစ္စည်း $count မျိုး',
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: PosColors.primaryDark,
            ),
          ),
          const Spacer(),
          if (canViewCost)
            Text(
              english
                  ? 'Total stock value: ${formatMmk(totalValue)}'
                  : 'စုစုပေါင်းတန်ဖိုး: ${formatMmk(totalValue)}',
              style: const TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
                color: PosColors.primaryDark,
              ),
            ),
        ],
      ),
    );
  }
}

class _StockActionsMenu extends StatelessWidget {
  const _StockActionsMenu({
    required this.sku,
    required this.english,
    required this.onEditProduct,
    required this.onViewLog,
    required this.onEditPhoto,
    required this.onPrintBarcode,
    required this.onAddVariant,
    required this.onAdjust,
    required this.onArchive,
    required this.onRestore,
    required this.onDelete,
    this.isArchived = false,
    this.compact = false,
    this.canManage = true,
  });

  final String sku;
  final bool english;
  final VoidCallback onEditProduct;
  final VoidCallback onViewLog;
  final VoidCallback onEditPhoto;
  final VoidCallback onPrintBarcode;
  final VoidCallback onAddVariant;
  final VoidCallback onAdjust;
  final VoidCallback onArchive;
  final VoidCallback onRestore;
  final VoidCallback onDelete;
  final bool isArchived;
  final bool compact;

  /// When false only read-only actions (product log) are listed.
  final bool canManage;

  Widget _item(IconData icon, String label) => Row(
    children: [
      Icon(icon, size: 18),
      const SizedBox(width: 8),
      Flexible(child: Text(label, overflow: TextOverflow.ellipsis)),
    ],
  );

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<_StockAction>(
      key: Key('stock_actions_$sku'),
      tooltip: english ? 'Product actions' : 'ပစ္စည်း လုပ်ဆောင်ချက်များ',
      icon: Icon(Icons.more_vert, size: compact ? 20 : 22),
      padding: compact ? EdgeInsets.zero : const EdgeInsets.all(8),
      constraints: compact
          ? const BoxConstraints(minWidth: 32, minHeight: 32)
          : null,
      onSelected: (action) {
        switch (action) {
          case _StockAction.edit:
            onEditProduct();
          case _StockAction.log:
            onViewLog();
          case _StockAction.photo:
            onEditPhoto();
          case _StockAction.barcode:
            onPrintBarcode();
          case _StockAction.variant:
            onAddVariant();
          case _StockAction.adjust:
            onAdjust();
          case _StockAction.archive:
            onArchive();
          case _StockAction.restore:
            onRestore();
          case _StockAction.delete:
            onDelete();
        }
      },
      itemBuilder: (_) => [
        if (canManage && !isArchived) ...[
          PopupMenuItem(
            key: Key('edit_product_$sku'),
            value: _StockAction.edit,
            child: _item(
              Icons.edit_outlined,
              english ? 'Edit product' : 'ပစ္စည်းပြင်ဆင်မည်',
            ),
          ),
        ],
        PopupMenuItem(
          key: Key('product_log_$sku'),
          value: _StockAction.log,
          child: _item(
            Icons.history,
            english ? 'Product log' : 'ပစ္စည်းမှတ်တမ်း',
          ),
        ),
        if (canManage && !isArchived) ...[
          PopupMenuItem(
            key: Key('adjust_stock_$sku'),
            value: _StockAction.adjust,
            child: _item(
              Icons.tune,
              english ? 'Adjust stock' : 'Stock ညှိမည်',
            ),
          ),
          PopupMenuItem(
            value: _StockAction.photo,
            child: _item(
              Icons.photo_outlined,
              english ? 'Edit photo' : 'ပုံပြင်မည်',
            ),
          ),
          PopupMenuItem(
            key: Key('print_barcode_$sku'),
            value: _StockAction.barcode,
            child: _item(
              Icons.qr_code_2,
              english ? 'Print barcode' : 'Barcode ပုံနှိပ်မည်',
            ),
          ),
          PopupMenuItem(
            value: _StockAction.variant,
            child: _item(
              Icons.layers_outlined,
              english ? 'Add variant' : 'Variant ထည့်မည်',
            ),
          ),
          PopupMenuItem(
            key: Key('archive_product_$sku'),
            value: _StockAction.archive,
            child: _item(
              Icons.archive_outlined,
              english ? 'Archive (hide from POS)' : 'Archive လုပ်မည် (POS မှ ဖျောက်)',
            ),
          ),
        ],
        if (canManage && isArchived)
          PopupMenuItem(
            key: Key('restore_product_$sku'),
            value: _StockAction.restore,
            child: _item(
              Icons.unarchive_outlined,
              english ? 'Restore product' : 'ပြန်ဖွင့်မည် (Restore)',
            ),
          ),
        if (canManage)
          PopupMenuItem(
            key: Key('delete_product_$sku'),
            value: _StockAction.delete,
            child: _item(
              Icons.delete_forever_outlined,
              english ? 'Delete permanently' : 'အပြီးဖျက်မည်',
            ),
          ),
      ],
    );
  }
}

class _StockLevelBar extends StatelessWidget {
  const _StockLevelBar({
    required this.qtyOnHand,
    required this.lowStockThreshold,
    required this.color,
  });

  final double qtyOnHand;
  final double lowStockThreshold;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final target = lowStockThreshold > 0 ? lowStockThreshold * 2.5 : 20.0;
    final ratio = qtyOnHand <= 0 ? 0.0 : (qtyOnHand / target).clamp(0.08, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(2),
      child: LinearProgressIndicator(
        value: ratio,
        minHeight: 3,
        backgroundColor: PosColors.borderOf(context),
        valueColor: AlwaysStoppedAnimation<Color>(color),
      ),
    );
  }
}

class _CompactStockRow extends StatelessWidget {
  const _CompactStockRow({
    required this.item,
    this.categoryName,
    this.bulkUnit,
    required this.wide,
    required this.isFirst,
    required this.isLast,
    required this.expanded,
    required this.canManage,
    required this.canViewCost,
    required this.english,
    this.onQuickStep,
    required this.onToggleExpand,
    required this.onEditProduct,
    required this.onViewLog,
    required this.onPrintBarcode,
    required this.onAddVariant,
    required this.onAdjust,
    required this.onEditPhoto,
    required this.onArchive,
    required this.onRestore,
    required this.onDelete,
  });

  final InventoryItem item;
  final String? categoryName;
  final ProductUnit? bulkUnit;
  final bool wide;
  final bool isFirst;
  final bool isLast;
  final bool expanded;
  final bool canManage;
  final bool canViewCost;
  final bool english;
  final ValueChanged<double>? onQuickStep;
  final VoidCallback onToggleExpand;
  final VoidCallback onEditProduct;
  final VoidCallback onViewLog;
  final VoidCallback onPrintBarcode;
  final VoidCallback onAddVariant;
  final VoidCallback onAdjust;
  final VoidCallback onEditPhoto;
  final VoidCallback onArchive;
  final VoidCallback onRestore;
  final VoidCallback onDelete;

  String? _cartonBreakdown() {
    final u = bulkUnit;
    if (u == null || u.conversionToBase <= 1 || item.qtyOnHand < u.conversionToBase) {
      return null;
    }
    final cartons = (item.qtyOnHand / u.conversionToBase).floor();
    final rem = item.qtyOnHand - (cartons * u.conversionToBase);
    if (rem <= 0.0001) {
      return '$cartons ${u.unitName}';
    }
    return '$cartons ${u.unitName} + ${formatQty(rem)} ${item.baseUnitName}';
  }

  @override
  Widget build(BuildContext context) {
    final out = item.isOutOfStock;
    final low = item.isLowStock;
    final qtyColor = out
        ? PosColors.danger
        : (low ? PosColors.warning : PosColors.primary);
    final hasVariant = item.variant != null && item.variant!.hasAttributes;
    final cartonText = _cartonBreakdown();

    final subtitleParts = <String>[
      if (wide && (categoryName ?? '').trim().isNotEmpty) categoryName!.trim(),
      if (hasVariant) item.variant!.summaryLabel,
      if (!wide && cartonText != null) cartonText,
      if (!wide && canViewCost && item.costPrice > 0) formatMmk(item.costPrice),
    ];

    final radius = BorderRadius.vertical(
      top: isFirst ? const Radius.circular(12) : Radius.zero,
      bottom: isLast ? const Radius.circular(12) : Radius.zero,
    );

    final cardBorderColor = out
        ? PosColors.danger.withValues(alpha: 0.35)
        : (low ? PosColors.warning.withValues(alpha: 0.4) : PosColors.border);
    return Container(
      margin: wide ? EdgeInsets.zero : const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: expanded ? PosColors.surface : Colors.white,
        borderRadius: wide ? radius : BorderRadius.circular(14),
        border: wide
            ? Border(
                left: const BorderSide(color: PosColors.border),
                right: const BorderSide(color: PosColors.border),
                top: isFirst
                    ? const BorderSide(color: PosColors.border)
                    : BorderSide.none,
                bottom: const BorderSide(color: PosColors.border),
              )
            : Border.all(color: cardBorderColor),
        boxShadow: wide ? null : PosShadows.card,
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            key: Key('compact_stock_row_${item.sku}'),
            onTap: onToggleExpand,
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Container(
                    width: 3,
                    color: out
                        ? PosColors.danger
                        : (low ? PosColors.warning : Colors.transparent),
                  ),
                  Expanded(
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: wide ? 10 : 12,
                        vertical: wide ? 8 : 11,
                      ),
                      child: Row(
                        children: [
                          ProductPhoto(
                            photoBase64: item.photoBase64,
                            size: wide ? 38 : 44,
                            radius: wide ? 8 : 10,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  item.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: wide ? 13.5 : 14.5,
                                    fontWeight: FontWeight.w700,
                                    color: PosColors.textPrimary,
                                    height: 1.25,
                                  ),
                                ),
                                if (subtitleParts.isNotEmpty) ...[
                                  const SizedBox(height: 1),
                                  Text(
                                    subtitleParts.join(' · '),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      color: PosColors.textSecondary,
                                      height: 1.2,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          if (wide) ...[
                            if (canViewCost)
                              SizedBox(
                                width: 96,
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      item.costPrice > 0
                                          ? formatMmk(item.costPrice)
                                          : '—',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                        color: PosColors.textPrimary,
                                      ),
                                    ),
                                    Text(
                                      '/${item.baseUnitName}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 10.5,
                                        color: PosColors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            SizedBox(
                              width: 108,
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: qtyColor.withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 6,
                                        height: 6,
                                        decoration: BoxDecoration(
                                          color: qtyColor,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                      Flexible(
                                        child: Text(
                                          out
                                              ? (english ? 'Out' : 'ကုန်')
                                              : low
                                              ? (english ? 'Low stock' : 'နည်း')
                                              : (english ? 'In stock' : 'ရှိ'),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: qtyColor,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            SizedBox(
                              width: 88,
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Text(
                                    formatQty(item.qtyOnHand),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 13.5,
                                      color: qtyColor,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  Text(
                                    item.baseUnitName,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      color: PosColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (canViewCost)
                              SizedBox(
                                width: 104,
                                child: Text(
                                  item.costPrice > 0
                                      ? formatMmk(
                                          (item.qtyOnHand * item.costPrice)
                                              .round(),
                                        )
                                      : '—',
                                  textAlign: TextAlign.right,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: PosColors.textPrimary,
                                  ),
                                ),
                              ),
                            SizedBox(
                              width: 40,
                              child: Align(
                                alignment: Alignment.centerRight,
                                child: _StockActionsMenu(
                                  sku: item.sku,
                                  english: english,
                                  compact: true,
                                  canManage: canManage,
                                  isArchived: item.isArchived,
                                  onEditProduct: onEditProduct,
                                  onViewLog: onViewLog,
                                  onEditPhoto: onEditPhoto,
                                  onPrintBarcode: onPrintBarcode,
                                  onAddVariant: onAddVariant,
                                  onAdjust: onAdjust,
                                  onArchive: onArchive,
                                  onRestore: onRestore,
                                  onDelete: onDelete,
                                ),
                              ),
                            ),
                          ] else ...[
                            const SizedBox(width: 8),
                            ConstrainedBox(
                              constraints: const BoxConstraints(minWidth: 66),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: qtyColor.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(999),
                                    ),
                                    child: Text(
                                      '${formatQty(item.qtyOnHand)} ${item.baseUnitName}',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w800,
                                        color: qtyColor,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  SizedBox(
                                    width: 58,
                                    child: _StockLevelBar(
                                      qtyOnHand: item.qtyOnHand,
                                      lowStockThreshold: item.lowStockThreshold,
                                      color: qtyColor,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              expanded ? Icons.expand_less : Icons.expand_more,
                              size: 18,
                              color: PosColors.textMuted,
                            ),
                            _StockActionsMenu(
                              sku: item.sku,
                              english: english,
                              compact: true,
                              canManage: canManage,
                              isArchived: item.isArchived,
                              onEditProduct: onEditProduct,
                              onViewLog: onViewLog,
                              onEditPhoto: onEditPhoto,
                              onPrintBarcode: onPrintBarcode,
                              onAddVariant: onAddVariant,
                              onAdjust: onAdjust,
                              onArchive: onArchive,
                              onRestore: onRestore,
                              onDelete: onDelete,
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
              key: Key('compact_stock_details_${item.sku}'),
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
              decoration: const BoxDecoration(
                color: PosColors.surface,
                border: Border(top: BorderSide(color: PosColors.border)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 6,
                    runSpacing: 5,
                    children: [
                      if (bulkUnit != null && bulkUnit!.conversionToBase > 1)
                        _InfoPill(
                          icon: Icons.inventory_2_outlined,
                          text:
                              '1 ${bulkUnit!.unitName} = ${formatQty(bulkUnit!.conversionToBase)} ${item.baseUnitName}'
                              '${cartonText != null ? ' ($cartonText)' : ''}',
                          color: PosColors.primaryDark,
                        ),
                      if (canViewCost && item.costPrice > 0)
                        _InfoPill(
                          icon: Icons.price_change_outlined,
                          text: english
                              ? 'Cost: ${formatMmk(item.costPrice)}'
                              : 'အရင်း: ${formatMmk(item.costPrice)}',
                        ),
                      if (out)
                        _InfoPill(
                          icon: Icons.error_outline,
                          text: english ? 'Out of stock' : 'ကုန်နေသည်',
                          color: PosColors.danger,
                        )
                      else if (low)
                        _InfoPill(
                          icon: Icons.warning_amber_rounded,
                          text: english ? 'Low stock' : 'Stock နည်းနေသည်',
                          color: PosColors.warning,
                        ),
                      if (hasVariant) ...[
                        if (item.variant!.color?.isNotEmpty == true)
                          _VariantTag(
                            english
                                ? 'Color: ${item.variant!.color}'
                                : 'အရောင်: ${item.variant!.color}',
                          ),
                        if (item.variant!.size?.isNotEmpty == true)
                          _VariantTag(
                            english
                                ? 'Size: ${item.variant!.size}'
                                : 'ဆိုဒ်: ${item.variant!.size}',
                          ),
                        if (item.variant!.flavor?.isNotEmpty == true)
                          _VariantTag(
                            english
                                ? 'Flavor: ${item.variant!.flavor}'
                                : 'အရသာ: ${item.variant!.flavor}',
                          ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      if (canManage) ...[
                        _CompactActionButton(
                          icon: Icons.tune,
                          label: english ? 'Adjust' : 'Stock ညှိ',
                          highlighted: true,
                          onPressed: onAdjust,
                        ),
                        _CompactActionButton(
                          icon: Icons.edit_outlined,
                          label: english ? 'Edit' : 'ပြင်ဆင်',
                          onPressed: onEditProduct,
                        ),
                        _CompactActionButton(
                          icon: Icons.qr_code_2,
                          label: english ? 'Barcode' : 'Barcode',
                          onPressed: onPrintBarcode,
                        ),
                        _CompactActionButton(
                          icon: Icons.photo_outlined,
                          label: english ? 'Photo' : 'ပုံ',
                          onPressed: onEditPhoto,
                        ),
                        _CompactActionButton(
                          icon: Icons.layers_outlined,
                          label: english ? 'Variant' : 'Variant',
                          onPressed: onAddVariant,
                        ),
                      ],
                      _CompactActionButton(
                        icon: Icons.history,
                        label: english ? 'Log' : 'မှတ်တမ်း',
                        onPressed: onViewLog,
                      ),
                    ],
                  ),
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

class _CompactActionButton extends StatelessWidget {
  const _CompactActionButton({
    required this.icon,
    required this.label,
    required this.onPressed,
    this.highlighted = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback onPressed;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final isDark = PosColors.isDark(context);
    return OutlinedButton.icon(
      onPressed: onPressed,
      icon: Icon(icon, size: 15),
      label: Text(label, style: const TextStyle(fontSize: 12)),
      style: OutlinedButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        backgroundColor: highlighted
            ? PosColors.primaryLightOf(context)
            : PosColors.cardOf(context),
        foregroundColor: highlighted
            ? (isDark ? PosColors.darkPrimary : PosColors.primaryDark)
            : PosColors.textPrimaryOf(context),
        side: BorderSide(
          color: highlighted ? PosColors.primary : PosColors.borderOf(context),
        ),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );
  }
}

class _InventoryEmptyState extends StatelessWidget {
  const _InventoryEmptyState({required this.icon, required this.text});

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
    this.color = PosColors.textSecondary,
  });

  final IconData icon;
  final String text;
  final Color color;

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
          Icon(icon, size: 12, color: color),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StockItemCard extends StatelessWidget {
  const _StockItemCard({
    required this.item,
    required this.wide,
    required this.canManage,
    required this.canViewCost,
    required this.english,
    required this.onEditProduct,
    required this.onViewLog,
    required this.onPrintBarcode,
    required this.onAddVariant,
    required this.onAdjust,
    required this.onEditPhoto,
    required this.onArchive,
    required this.onRestore,
    required this.onDelete,
  });

  final InventoryItem item;
  final bool wide;
  final bool canManage;
  final bool canViewCost;
  final bool english;
  final VoidCallback onEditProduct;
  final VoidCallback onViewLog;
  final VoidCallback onPrintBarcode;
  final VoidCallback onAddVariant;
  final VoidCallback onAdjust;
  final VoidCallback onEditPhoto;
  final VoidCallback onArchive;
  final VoidCallback onRestore;
  final VoidCallback onDelete;

  Widget _actions() => _StockActionsMenu(
    sku: item.sku,
    english: english,
    canManage: canManage,
    isArchived: item.isArchived,
    onEditProduct: onEditProduct,
    onViewLog: onViewLog,
    onEditPhoto: onEditPhoto,
    onPrintBarcode: onPrintBarcode,
    onAddVariant: onAddVariant,
    onAdjust: onAdjust,
    onArchive: onArchive,
    onRestore: onRestore,
    onDelete: onDelete,
  );

  @override
  Widget build(BuildContext context) {
    final out = item.isOutOfStock;
    final low = item.isLowStock;
    final qtyColor = out
        ? PosColors.danger
        : (low ? PosColors.warning : PosColors.primary);
    final hasVariant = item.variant != null && item.variant!.hasAttributes;

    if (wide) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: PosColors.border),
        ),
        child: Row(
          children: [
            ProductPhoto(photoBase64: item.photoBase64, size: 48),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (hasVariant)
                    Text(
                      item.variant!.summaryLabel,
                      style: const TextStyle(fontSize: 12),
                    ),
                ],
              ),
            ),
            SizedBox(
              width: 100,
              child: Text(
                '${formatQty(item.qtyOnHand)} ${item.baseUnitName}',
                style: TextStyle(color: qtyColor, fontWeight: FontWeight.w700),
              ),
            ),
            SizedBox(
              width: 110,
              child: Text(
                out
                    ? (english ? 'Out of stock' : 'ကုန်နေသည်')
                    : low
                    ? (english ? 'Low stock' : 'Stock နည်း')
                    : (english ? 'In stock' : 'လက်ကျန်ရှိ'),
                style: TextStyle(color: qtyColor, fontWeight: FontWeight.w600),
              ),
            ),
            if (canViewCost)
              SizedBox(
                width: 100,
                child: Text(
                  item.costPrice > 0 ? formatMmk(item.costPrice) : '—',
                ),
              ),
            SizedBox(
              width: 48,
              child: Align(
                alignment: Alignment.centerRight,
                child: _actions(),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: out
              ? PosColors.danger.withValues(alpha: 0.4)
              : (low
                    ? PosColors.warning.withValues(alpha: 0.45)
                    : PosColors.border),
        ),
        boxShadow: PosShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              ProductPhoto(photoBase64: item.photoBase64, size: 56, radius: 12),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  item.name,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: PosColors.textPrimary,
                    height: 1.3,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: qtyColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${formatQty(item.qtyOnHand)} ${item.baseUnitName}',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                    color: qtyColor,
                  ),
                ),
              ),
              _actions(),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 5,
            children: [
              if (canViewCost && item.costPrice > 0)
                _InfoPill(
                  icon: Icons.price_change_outlined,
                  text: english
                      ? 'Cost: ${formatMmk(item.costPrice)}'
                      : 'အရင်း: ${formatMmk(item.costPrice)}',
                ),
              if (out)
                _InfoPill(
                  icon: Icons.error_outline,
                  text: english ? 'Out of stock' : 'ကုန်နေသည်',
                  color: PosColors.danger,
                )
              else if (low)
                _InfoPill(
                  icon: Icons.warning_amber_rounded,
                  text: english ? 'Low stock' : 'Stock နည်းနေသည်',
                  color: PosColors.warning,
                ),
            ],
          ),
          if (hasVariant) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                if (item.variant!.color?.isNotEmpty == true)
                  _VariantTag(
                    english
                        ? 'Color: ${item.variant!.color}'
                        : 'အရောင်: ${item.variant!.color}',
                  ),
                if (item.variant!.size?.isNotEmpty == true)
                  _VariantTag(
                    english
                        ? 'Size: ${item.variant!.size}'
                        : 'ဆိုဒ်: ${item.variant!.size}',
                  ),
                if (item.variant!.flavor?.isNotEmpty == true)
                  _VariantTag(
                    english
                        ? 'Flavor: ${item.variant!.flavor}'
                        : 'အရသာ: ${item.variant!.flavor}',
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _StockMovementTile extends StatelessWidget {
  const _StockMovementTile({required this.movement, required this.english});

  final StockMovement movement;
  final bool english;

  @override
  Widget build(BuildContext context) {
    final isNeg = movement.qtyChange < 0;
    final color = isNeg ? PosColors.danger : PosColors.success;
    final sign = movement.qtyChange > 0 ? '+' : '';
    final typeLabel = switch (movement.movementType) {
      'PURCHASE_RECEIVE' => english ? 'Purchase receive' : 'ကုန်အဝင်',
      'ADJUSTMENT' => english ? 'Adjustment' : 'ညှိနှိုင်း',
      'DAMAGE' => english ? 'Damage' : 'ပျက်စီး',
      'LOSS' => english ? 'Loss / expired' : 'ပျောက်ဆုံး',
      'SALE' => english ? 'Sale' : 'အရောင်း',
      'VOID_RESTORE' => english ? 'Void restore' : 'Void ပြန်ထည့်',
      'REFUND_RETURN' => english ? 'Refund return' : 'Refund ပြန်ဝင်',
      _ => movement.movementType,
    };

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: PosColors.border),
        boxShadow: PosShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  typeLabel,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  formatDateTime(movement.createdAt),
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: PosColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            movement.productName,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: PosColors.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${movement.sku} • ${movement.createdBy}'
            '${movement.note != null ? ' • ${movement.note}' : ''}',
            style: const TextStyle(
              fontSize: 11.5,
              color: PosColors.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: Text(
                  english
                      ? 'Left ${formatQty(movement.balanceAfter)} ${movement.baseUnitName}'
                      : 'ကျန် ${formatQty(movement.balanceAfter)} ${movement.baseUnitName}',
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: PosColors.textSecondary,
                  ),
                ),
              ),
              Text(
                '$sign${formatQty(movement.qtyChange)} ${movement.baseUnitName}',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
