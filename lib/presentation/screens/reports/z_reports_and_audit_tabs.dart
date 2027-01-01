part of '../reports_screen.dart';

class _ZReportsTab extends StatelessWidget {
  const _ZReportsTab({
    required this.loading,
    required this.shiftHistory,
    required this.dateFilter,
    required this.onDateFilterChanged,
    required this.onRefresh,
    required this.onOpenShiftReport,
  });

  final bool loading;
  final List<ShiftRecord> shiftHistory;
  final DateFilterSelection dateFilter;
  final ValueChanged<DateFilterSelection> onDateFilterChanged;
  final VoidCallback onRefresh;
  final ValueChanged<ShiftRecord> onOpenShiftReport;

  @override
  Widget build(BuildContext context) {
    final filteredShifts = shiftHistory
        .where((s) => dateFilter.matches(s.closedAt ?? s.openedAt))
        .toList();

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        _TabHeader(
          icon: Icons.fact_check_outlined,
          title:
              'ဆိုင်းပိတ် စာရင်းချုပ် မှတ်တမ်း (${filteredShifts.length})',
          loading: loading,
          onRefresh: onRefresh,
        ),
        const SizedBox(height: 10),
        DateFilterBar(
          keyPrefix: 'z_report_date',
          value: dateFilter,
          onChanged: onDateFilterChanged,
        ),
        const SizedBox(height: 12),
        if (filteredShifts.isEmpty)
          _EmptyStateCard(
            icon: Icons.fact_check_outlined,
            text: dateFilter.isActive
                ? 'ရွေးထားသော ရက်အတွင်း Z-Report မှတ်တမ်း မရှိပါ။'
                : 'ဆိုင်းပိတ် Z-Report မှတ်တမ်း မရှိသေးပါ။',
          )
        else
          ...filteredShifts.map(
            (closedShift) => _ClosedShiftTile(
              shift: closedShift,
              onTap: () => onOpenShiftReport(closedShift),
            ),
          ),
      ],
    );
  }
}

class _AuditTrailTab extends ConsumerWidget {
  const _AuditTrailTab({
    required this.loading,
    required this.auditLogs,
    required this.filter,
    required this.searchQuery,
    required this.dateFilter,
    required this.onFilterChanged,
    required this.onSearchChanged,
    required this.onDateFilterChanged,
    required this.onResetFilters,
    required this.onRefresh,
    required this.isEnglish,
  });

  final bool loading;
  final List<AuditLogEntry> auditLogs;
  final _AuditFilter filter;
  final String searchQuery;
  final DateFilterSelection dateFilter;
  final ValueChanged<_AuditFilter> onFilterChanged;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<DateFilterSelection> onDateFilterChanged;
  final VoidCallback onResetFilters;
  final VoidCallback onRefresh;
  final bool isEnglish;

  IconData _auditIcon(AuditActionType action) {
    return switch (action) {
      AuditActionType.saleVoided => Icons.cancel_outlined,
      AuditActionType.saleRefunded => Icons.undo_rounded,
      AuditActionType.discountApplied => Icons.local_offer_outlined,
      AuditActionType.creditRepayment => Icons.payments_outlined,
      AuditActionType.shiftOpened => Icons.lock_open_outlined,
      AuditActionType.shiftClosed => Icons.lock_clock_outlined,
      AuditActionType.cashIn => Icons.move_to_inbox_outlined,
      AuditActionType.cashOut => Icons.outbox_outlined,
      AuditActionType.stockAdjusted => Icons.tune_rounded,
      AuditActionType.productUpdated => Icons.edit_outlined,
      AuditActionType.productArchived => Icons.archive_outlined,
      AuditActionType.productRestored => Icons.unarchive_outlined,
      AuditActionType.productDeleted ||
      AuditActionType.customerDeleted ||
      AuditActionType.supplierDeleted => Icons.delete_outline,
      AuditActionType.staffPinSwitch => Icons.badge_outlined,
      AuditActionType.costProfitUnlocked => Icons.visibility_outlined,
      AuditActionType.purchaseOrderCreated ||
      AuditActionType.purchaseStockReceived ||
      AuditActionType.supplierPayment => Icons.local_shipping_outlined,
      AuditActionType.barcodeLabelsPrinted => Icons.qr_code_2,
    };
  }

  bool _matchesCategory(_AuditFilter target, AuditActionType action) {
    return switch (target) {
      _AuditFilter.all => true,
      _AuditFilter.salesAndCash =>
        action == AuditActionType.saleVoided ||
            action == AuditActionType.saleRefunded ||
            action == AuditActionType.discountApplied ||
            action == AuditActionType.creditRepayment ||
            action == AuditActionType.shiftOpened ||
            action == AuditActionType.shiftClosed ||
            action == AuditActionType.cashIn ||
            action == AuditActionType.cashOut,
      _AuditFilter.stockAndPo =>
        action == AuditActionType.stockAdjusted ||
            action == AuditActionType.productUpdated ||
            action == AuditActionType.productArchived ||
            action == AuditActionType.productRestored ||
            action == AuditActionType.barcodeLabelsPrinted ||
            action == AuditActionType.purchaseOrderCreated ||
            action == AuditActionType.purchaseStockReceived ||
            action == AuditActionType.supplierPayment,
      _AuditFilter.staff =>
        action == AuditActionType.staffPinSwitch ||
            action == AuditActionType.costProfitUnlocked ||
            action == AuditActionType.productDeleted ||
            action == AuditActionType.customerDeleted ||
            action == AuditActionType.supplierDeleted,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final q = searchQuery.trim().toLowerCase();
    bool matchesBase(AuditLogEntry e) {
      if (!dateFilter.matches(e.createdAt)) return false;
      if (q.isEmpty) return true;
      return e.details.toLowerCase().contains(q) ||
          e.actorName.toLowerCase().contains(q) ||
          (e.approvedByName?.toLowerCase().contains(q) ?? false) ||
          (e.reason?.toLowerCase().contains(q) ?? false) ||
          e.action.label.toLowerCase().contains(q);
    }

    final baseFiltered = auditLogs.where(matchesBase).toList();
    final filtered = baseFiltered
        .where((e) => _matchesCategory(filter, e.action))
        .toList();
    final hasActiveFilters =
        filter != _AuditFilter.all ||
        q.isNotEmpty ||
        dateFilter.preset != DateFilterPreset.all;

    final voidRefundCount = filtered
        .where(
          (e) =>
              e.action == AuditActionType.saleVoided ||
              e.action == AuditActionType.saleRefunded,
        )
        .length;
    final cashInTotal = filtered
        .where((e) => e.action == AuditActionType.cashIn)
        .fold<int>(0, (sum, e) => sum + (e.amountMmk ?? 0));
    final cashOutTotal = filtered
        .where((e) => e.action == AuditActionType.cashOut)
        .fold<int>(0, (sum, e) => sum + (e.amountMmk ?? 0));

    final filterDefs = [
      (
        type: _AuditFilter.all,
        key: 'audit_filter_all',
        icon: Icons.apps_rounded,
        label: isEnglish ? 'All' : 'အားလုံး',
      ),
      (
        type: _AuditFilter.salesAndCash,
        key: 'audit_filter_sales',
        icon: Icons.receipt_long_outlined,
        label: isEnglish ? 'Sales & Cash' : 'အရောင်း / ငွေသား',
      ),
      (
        type: _AuditFilter.stockAndPo,
        key: 'audit_filter_stock',
        icon: Icons.inventory_2_outlined,
        label: isEnglish ? 'Stock & PO' : 'Stock / PO',
      ),
      (
        type: _AuditFilter.staff,
        key: 'audit_filter_staff',
        icon: Icons.admin_panel_settings_outlined,
        label: isEnglish ? 'Staff' : 'ဝန်ထမ်း',
      ),
    ];

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        _TabHeader(
          icon: Icons.policy_outlined,
          title: isEnglish
              ? 'Audit Trail (${filtered.length})'
              : 'လုပ်ဆောင်ချက် မှတ်တမ်း (${filtered.length})',
          loading: loading,
          onRefresh: onRefresh,
        ),
        const SizedBox(height: 10),
        PosKpiStrip(
          tiles: [
            PosKpiTile(
              icon: Icons.list_alt_outlined,
              label: isEnglish ? 'Events' : 'မှတ်တမ်းစုစုပေါင်း',
              value: '${filtered.length}',
            ),
            PosKpiTile(
              icon: Icons.undo_rounded,
              label: isEnglish ? 'Void / Refund' : 'Void / Refund',
              value: '$voidRefundCount',
              accentColor: PosColors.danger,
            ),
            PosKpiTile(
              icon: Icons.move_to_inbox_outlined,
              label: isEnglish ? 'Cash In' : 'ငွေသွင်း',
              value: formatMmk(cashInTotal),
              accentColor: PosColors.success,
            ),
            PosKpiTile(
              icon: Icons.outbox_outlined,
              label: isEnglish ? 'Cash Out' : 'ငွေထုတ်',
              value: formatMmk(cashOutTotal),
              accentColor: PosColors.danger,
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: PosColors.cardOf(context),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: PosColors.borderOf(context)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextField(
                key: const Key('audit_search_field'),
                onChanged: onSearchChanged,
                decoration: InputDecoration(
                  hintText: isEnglish
                      ? 'Search action, staff, or reason...'
                      : 'လုပ်ဆောင်ချက်၊ ဝန်ထမ်း သို့မဟုတ် အကြောင်းအရင်း ရှာပါ...',
                  prefixIcon: const Icon(Icons.search, size: 19),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              DateFilterBar(
                keyPrefix: 'audit_date',
                value: dateFilter,
                onChanged: onDateFilterChanged,
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (var i = 0; i < filterDefs.length; i++) ...[
                      if (i > 0) const SizedBox(width: 6),
                      Builder(
                        builder: (context) {
                          final def = filterDefs[i];
                          final selected = filter == def.type;
                          final count = baseFiltered
                              .where(
                                (e) => _matchesCategory(def.type, e.action),
                              )
                              .length;
                          final isDark = PosColors.isDark(context);
                          return FilterChip(
                            key: Key(def.key),
                            showCheckmark: false,
                            visualDensity: VisualDensity.compact,
                            avatar: Icon(
                              def.icon,
                              size: 15,
                              color: selected
                                  ? (isDark
                                        ? PosColors.darkPrimary
                                        : PosColors.primaryDark)
                                  : PosColors.textSecondary,
                            ),
                            label: Text(
                              '${def.label} ($count)',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                                color: selected
                                    ? (isDark
                                          ? PosColors.darkPrimary
                                          : PosColors.primaryDark)
                                    : PosColors.textPrimary,
                              ),
                            ),
                            selected: selected,
                            selectedColor: PosColors.primaryLightOf(context),
                            backgroundColor: PosColors.surfaceOf(context),
                            side: BorderSide(
                              color: selected
                                  ? PosColors.primary.withValues(alpha: 0.5)
                                  : PosColors.borderOf(context),
                            ),
                            onSelected: (_) => onFilterChanged(def.type),
                          );
                        },
                      ),
                    ],
                  ],
                ),
              ),
              if (hasActiveFilters) ...[
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    key: const Key('audit_reset_filters_button'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: onResetFilters,
                    icon: const Icon(Icons.filter_alt_off_outlined, size: 16),
                    label: Text(
                      isEnglish ? 'Clear filters' : 'Filter အားလုံးရှင်းမည်',
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (filtered.isEmpty)
          const _EmptyStateCard(
            icon: Icons.policy_outlined,
            text: 'Audit မှတ်တမ်း မရှိသေးပါ။',
          )
        else
          ...filtered.map((entry) {
            final bgColor = _auditBadgeBgColor(entry.action);
            final accentColor = _auditBadgeTextColor(entry.action);
            return Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: PosColors.border),
                boxShadow: PosShadows.subtle,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: bgColor,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      _auditIcon(entry.action),
                      size: 18,
                      color: accentColor,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 7,
                                  vertical: 2.5,
                                ),
                                decoration: BoxDecoration(
                                  color: bgColor,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  entry.action.label,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: accentColor,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              formatDateTime(entry.createdAt),
                              style: const TextStyle(
                                fontSize: 11,
                                color: PosColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          entry.details,
                          style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            fontSize: 13.5,
                            color: PosColors.textPrimary,
                            height: 1.3,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${entry.actorName} (${entry.actorRole.label})'
                          '${entry.approvedByName != null ? ' • ခွင့်ပြုသူ: ${entry.approvedByName}' : ''}'
                          '${entry.amountMmk != null ? ' • ${formatMmk(entry.amountMmk!)}' : ''}'
                          '${entry.reason != null ? ' • ${entry.reason}' : ''}',
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: PosColors.textSecondary,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }
}
