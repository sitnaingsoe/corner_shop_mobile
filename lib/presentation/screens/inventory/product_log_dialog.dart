part of '../inventory_screen.dart';

class _ProductLogDialog extends ConsumerWidget {
  const _ProductLogDialog({required this.item});

  final InventoryItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 600),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(18, 16, 12, 10),
              child: Row(
                children: [
                  const Icon(Icons.history, color: PosColors.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${item.sku} • ${formatQty(item.qtyOnHand)} ${item.baseUnitName}',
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
            Expanded(
              child: _ProductLogContent(
                productId: item.productId,
                sku: item.sku,
                english: english,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductLogContent extends ConsumerStatefulWidget {
  const _ProductLogContent({
    required this.productId,
    required this.sku,
    required this.english,
  });

  final String productId;
  final String sku;
  final bool english;

  @override
  ConsumerState<_ProductLogContent> createState() => _ProductLogContentState();
}

class _ProductLogContentState extends ConsumerState<_ProductLogContent> {
  late Future<ProductLogBundle> _future;
  int _selectedSegment = 0;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<ProductLogBundle> _load() {
    return ref
        .read(inventoryNotifierProvider.notifier)
        .fetchProductLog(productId: widget.productId, sku: widget.sku);
  }

  @override
  Widget build(BuildContext context) {
    final roleCanViewCost = ref.watch(
      authNotifierProvider.select(
        (s) => s.session?.role.canViewCostAndProfit ?? false,
      ),
    );
    final profitUnlockedBy = ref.watch(
      inventoryNotifierProvider.select((s) => s.profitUnlockedByManagerName),
    );
    final canViewCost = roleCanViewCost || profitUnlockedBy != null;

    return FutureBuilder<ProductLogBundle>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        final bundle = snapshot.data ?? const ProductLogBundle();
        final movements = bundle.movements;
        final audits = bundle.auditLogs;

        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    children: [
                      ChoiceChip(
                        key: const Key('product_log_tab_movements'),
                        label: Text(
                          widget.english
                              ? 'Stock Movements (${movements.length})'
                              : 'Stock လှုပ်ရှားမှု (${movements.length})',
                        ),
                        selected: _selectedSegment == 0,
                        onSelected: (_) => setState(() => _selectedSegment = 0),
                      ),
                      const SizedBox(width: 8),
                      ChoiceChip(
                        key: const Key('product_log_tab_edits'),
                        label: Text(
                          widget.english
                              ? 'Edit / Audit Log (${audits.length})'
                              : 'ပြင်ဆင်မှု မှတ်တမ်း (${audits.length})',
                        ),
                        selected: _selectedSegment == 1,
                        onSelected: (_) => setState(() => _selectedSegment = 1),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Expanded(
              child: _selectedSegment == 0
                  ? (movements.isEmpty
                        ? Center(
                            child: Text(
                              widget.english
                                  ? 'No stock movements for this product yet.'
                                  : 'ဤပစ္စည်းအတွက် Stock လှုပ်ရှားမှု မှတ်တမ်း မရှိသေးပါ။',
                              style: const TextStyle(
                                color: PosColors.textSecondary,
                              ),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                            itemCount: movements.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, i) => _StockMovementTile(
                              movement: movements[i],
                              english: widget.english,
                            ),
                          ))
                  : (audits.isEmpty
                        ? Center(
                            child: Text(
                              widget.english
                                  ? 'No edit or audit logs for this product yet.'
                                  : 'ဤပစ္စည်းအတွက် ပြင်ဆင်မှု မှတ်တမ်း မရှိသေးပါ။',
                              style: const TextStyle(
                                color: PosColors.textSecondary,
                              ),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                            itemCount: audits.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 8),
                            itemBuilder: (_, i) => _ProductAuditLogTile(
                              log: audits[i],
                              english: widget.english,
                              canViewCost: canViewCost,
                            ),
                          )),
            ),
          ],
        );
      },
    );
  }
}

class _ProductAuditLogTile extends StatelessWidget {
  const _ProductAuditLogTile({
    required this.log,
    required this.english,
    required this.canViewCost,
  });

  final AuditLogEntry log;
  final bool english;
  final bool canViewCost;

  (IconData, Color) _actionStyle(AuditActionType action) {
    return switch (action) {
      AuditActionType.productUpdated => (
        Icons.edit_note_rounded,
        PosColors.primary,
      ),
      AuditActionType.productArchived ||
      AuditActionType.productRestored => (
        Icons.archive_outlined,
        PosColors.textSecondary,
      ),
      AuditActionType.productDeleted => (
        Icons.delete_forever_rounded,
        PosColors.danger,
      ),
      AuditActionType.stockAdjusted => (Icons.tune_rounded, PosColors.warning),
      AuditActionType.purchaseOrderCreated ||
      AuditActionType.purchaseStockReceived => (
        Icons.local_shipping_outlined,
        PosColors.success,
      ),
      AuditActionType.saleVoided || AuditActionType.saleRefunded => (
        Icons.undo_rounded,
        PosColors.danger,
      ),
      AuditActionType.barcodeLabelsPrinted => (
        Icons.qr_code_2_rounded,
        PosColors.textSecondary,
      ),
      _ => (Icons.history_rounded, PosColors.primary),
    };
  }

  bool _isCostPart(String part) {
    final lower = part.toLowerCase();
    return part.contains('အရင်းဈေး') || lower.contains('cost');
  }

  Widget _buildDiffChip(String rawPart) {
    final part = rawPart.trim();
    if (!canViewCost && _isCostPart(part)) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: PosColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.lock_outline,
              size: 12,
              color: PosColors.textMuted,
            ),
            const SizedBox(width: 4),
            Text(
              english ? 'Cost: ••• → •••' : 'အရင်းဈေး: ••• → •••',
              style: const TextStyle(
                fontSize: 11.5,
                color: PosColors.textMuted,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      );
    }

    final arrowIdx = part.indexOf('→');
    if (arrowIdx > 0) {
      final beforeFull = part.substring(0, arrowIdx).trim();
      final after = part.substring(arrowIdx + 1).trim();
      final colonIdx = beforeFull.indexOf(':');
      final fieldLabel = colonIdx > 0
          ? beforeFull.substring(0, colonIdx + 1).trim()
          : '';
      final beforeVal = colonIdx > 0
          ? beforeFull.substring(colonIdx + 1).trim()
          : beforeFull;

      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: PosColors.border),
        ),
        child: Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 4,
          children: [
            if (fieldLabel.isNotEmpty)
              Text(
                fieldLabel,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: PosColors.textSecondary,
                ),
              ),
            Text(
              beforeVal,
              style: const TextStyle(
                fontSize: 11.5,
                color: PosColors.textMuted,
                decoration: TextDecoration.lineThrough,
              ),
            ),
            const Icon(
              Icons.arrow_forward_rounded,
              size: 12,
              color: PosColors.textMuted,
            ),
            Text(
              after,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: PosColors.primaryDark,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: PosColors.border),
      ),
      child: Text(
        part,
        style: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: PosColors.textPrimary,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final (icon, accentColor) = _actionStyle(log.action);
    final hasReason = log.reason != null && log.reason!.trim().isNotEmpty;
    final hasApprover =
        log.approvedByName != null && log.approvedByName!.trim().isNotEmpty;
    final hasAmount = log.amountMmk != null && log.amountMmk! > 0;

    final dashIdx = log.details.indexOf(' — ');
    final headerSummary = dashIdx > 0
        ? log.details.substring(0, dashIdx).trim()
        : null;
    final diffParts = dashIdx > 0
        ? log.details
              .substring(dashIdx + 3)
              .split(' | ')
              .map((s) => s.trim())
              .where((s) => s.isNotEmpty)
              .toList()
        : const <String>[];

    return Container(
      key: Key('audit_log_tile_${log.id}'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: PosColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: PosColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(icon, size: 14, color: accentColor),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            log.action.label,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 12,
                              color: accentColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                formatDateTime(log.createdAt),
                style: const TextStyle(
                  fontSize: 11,
                  color: PosColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          if (diffParts.isNotEmpty) ...[
            if (headerSummary != null && headerSummary.isNotEmpty) ...[
              Text(
                headerSummary,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: PosColors.textSecondary,
                ),
              ),
              const SizedBox(height: 6),
            ],
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: diffParts.map(_buildDiffChip).toList(),
            ),
          ] else
            Text(
              (!canViewCost && _isCostPart(log.details))
                  ? (english
                        ? 'Cost price updated (hidden)'
                        : 'အရင်းဈေး ပြင်ဆင်ခဲ့သည် (ဖုံးထားသည်)')
                  : log.details,
              style: const TextStyle(
                fontSize: 12.5,
                color: PosColors.textPrimary,
              ),
            ),
          if (hasReason || hasAmount) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 4,
              children: [
                if (hasAmount)
                  _InfoPill(
                    icon: Icons.payments_outlined,
                    text: formatMmk(log.amountMmk!),
                    color: PosColors.textPrimary,
                  ),
                if (hasReason)
                  _InfoPill(
                    icon: Icons.comment_outlined,
                    text: log.reason!.trim(),
                  ),
              ],
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 10,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.person_outline,
                    size: 13,
                    color: PosColors.textSecondary,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${log.actorName} (${log.actorRole.label})',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: PosColors.textSecondary,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
              if (hasApprover)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: PosColors.success.withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.verified_user_outlined,
                        size: 12,
                        color: PosColors.success,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        english
                            ? 'Approved: ${log.approvedByName}'
                            : 'ခွင့်ပြုသူ: ${log.approvedByName}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: PosColors.success,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
