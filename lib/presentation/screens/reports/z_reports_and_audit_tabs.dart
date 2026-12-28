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
    required this.dateFilter,
    required this.onFilterChanged,
    required this.onDateFilterChanged,
    required this.onRefresh,
    required this.isEnglish,
  });

  final bool loading;
  final List<AuditLogEntry> auditLogs;
  final _AuditFilter filter;
  final DateFilterSelection dateFilter;
  final ValueChanged<_AuditFilter> onFilterChanged;
  final ValueChanged<DateFilterSelection> onDateFilterChanged;
  final VoidCallback onRefresh;
  final bool isEnglish;

  bool _matchesFilter(AuditActionType action) {
    return switch (filter) {
      _AuditFilter.all => true,
      _AuditFilter.salesVoidRefund =>
        action == AuditActionType.saleVoided ||
            action == AuditActionType.saleRefunded ||
            action == AuditActionType.discountApplied ||
            action == AuditActionType.creditRepayment,
      _AuditFilter.shiftAndCash =>
        action == AuditActionType.shiftOpened ||
            action == AuditActionType.shiftClosed ||
            action == AuditActionType.cashIn ||
            action == AuditActionType.cashOut,
      _AuditFilter.stockAndCost =>
                    action == AuditActionType.stockAdjusted ||
            action == AuditActionType.productUpdated ||
            action == AuditActionType.productArchived ||
            action == AuditActionType.productRestored ||
            action == AuditActionType.productDeleted ||
            action == AuditActionType.purchaseOrderCreated ||
            action == AuditActionType.purchaseStockReceived ||
            action == AuditActionType.supplierPayment ||
            action == AuditActionType.barcodeLabelsPrinted,
      _AuditFilter.staffPin =>
        action == AuditActionType.staffPinSwitch ||
            action == AuditActionType.costProfitUnlocked,
    };
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filtered = auditLogs
        .where(
          (e) => _matchesFilter(e.action) && dateFilter.matches(e.createdAt),
        )
        .toList();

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
        DateFilterBar(
          keyPrefix: 'audit_date',
          value: dateFilter,
          onChanged: onDateFilterChanged,
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final item in const [
              (_AuditFilter.all, 'အားလုံး', 'audit_filter_all'),
              (
                _AuditFilter.salesVoidRefund,
                'ပယ်ဖျက်/ပြန်အမ်း နှင့် အကြွေး',
                'audit_filter_sales',
              ),
              (
                _AuditFilter.shiftAndCash,
                'ဆိုင်း / ငွေသား',
                'audit_filter_shift_cash',
              ),
              (
                _AuditFilter.stockAndCost,
                'ဝယ်ယူမှု',
                'audit_filter_stock',
              ),
              (_AuditFilter.staffPin, 'PIN ပြောင်း', 'audit_filter_staff'),
            ])
              FilterChip(
                key: Key(item.$3),
                label: Text(item.$2),
                selected: filter == item.$1,
                onSelected: (_) => onFilterChanged(item.$1),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (filtered.isEmpty)
          const _EmptyStateCard(
            icon: Icons.policy_outlined,
            text: 'Audit မှတ်တမ်း မရှိသေးပါ။',
          )
        else
          ...filtered.map(
            (entry) => Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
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
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: _auditBadgeBgColor(entry.action),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            entry.action.label,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: _auditBadgeTextColor(entry.action),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        formatDateTime(entry.createdAt),
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: PosColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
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
                    'လုပ်ဆောင်သူ: ${entry.actorName} (${entry.actorRole.label})'
                    '${entry.approvedByName != null ? ' • ခွင့်ပြုသူ: ${entry.approvedByName}' : ''}'
                    '${entry.amountMmk != null ? ' • ${formatMmk(entry.amountMmk!)}' : ''}'
                    '${entry.reason != null ? ' • အကြောင်းအရင်း: ${entry.reason}' : ''}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: PosColors.textSecondary,
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
