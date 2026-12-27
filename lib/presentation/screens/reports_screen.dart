import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../l10n/ui.dart';

import '../../domain/entities/audit_entities.dart';
import '../../domain/entities/inventory_entities.dart';
import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/shift_entities.dart';
import '../l10n/app_language.dart';
import '../providers/auth_provider.dart';
import '../providers/inventory_provider.dart';
import '../providers/shift_provider.dart';
import '../theme/pos_theme.dart';
import '../utils/formatters.dart';
import '../widgets/date_filter_bar.dart';
import '../widgets/pos_ui_kit.dart';
import '../widgets/pin_dialogs.dart';
import '../widgets/shift_dialogs.dart';

/// Focused sub-sections within [ReportsView] so financial reports, Z-report
/// history, and audit trail logs do not clutter a single scroll view.
enum ReportSection { salesEod, zReports, auditTrail }

enum _AuditFilter { all, salesVoidRefund, shiftAndCash, stockAndCost, staffPin }

class ReportsView extends ConsumerStatefulWidget {
  const ReportsView({super.key, this.initialSection = ReportSection.salesEod});

  final ReportSection initialSection;

  @override
  ConsumerState<ReportsView> createState() => _ReportsViewState();
}

class _ReportsViewState extends ConsumerState<ReportsView> {
  bool _loading = false;
  late ReportSection _section;
  _AuditFilter _auditFilter = _AuditFilter.all;
  DateFilterSelection _eodDateFilter = const DateFilterSelection.today();
  DateFilterSelection _zReportDateFilter = const DateFilterSelection.all();
  DateFilterSelection _auditDateFilter = const DateFilterSelection.all();

  @override
  void initState() {
    super.initState();
    _section = widget.initialSection;
    Future.microtask(_load);
  }

  @override
  void didUpdateWidget(covariant ReportsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialSection != oldWidget.initialSection) {
      _section = widget.initialSection;
    }
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      await Future.wait([
        ref.read(inventoryNotifierProvider.notifier).refreshReports(),
        ref.read(shiftNotifierProvider.notifier).refreshShiftState(),
      ]);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openPastZReport(ShiftRecord shift) async {
    final report = await ref
        .read(shiftNotifierProvider.notifier)
        .loadZReport(shift);
    if (!mounted || report == null) return;
    await showShiftReportDialog(context, report: report);
  }

  Future<void> _pickReportDate(DateTime current) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2024),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (picked != null && mounted) {
      final day = DateTime(picked.year, picked.month, picked.day);
      setState(() {
        _eodDateFilter = DateFilterSelection.custom(
          DateTimeRange(start: day, end: day),
        );
      });
      await ref.read(inventoryNotifierProvider.notifier).setReportDate(day);
    }
  }

  Future<void> _onEodFilterChanged(DateFilterSelection next) async {
    setState(() => _eodDateFilter = next);
    final range = next.resolveRange();
    if (range == null) return;
    await ref
        .read(inventoryNotifierProvider.notifier)
        .setReportRange(range.start, range.end);
  }

  Future<void> _unlockProfit() async {
    final approver = await requestManagerApproval(
      context,
      ref,
      actionTitle: 'အရင်းဈေးနှင့် အသားတင်အမြတ် ကြည့်ရှုရန်',
    );
    if (approver == null || !mounted) return;
    await ref
        .read(inventoryNotifierProvider.notifier)
        .unlockProfitWithManagerPin(approver);
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(inventoryNotifierProvider);
    final shiftHistory = ref.watch(
      shiftNotifierProvider.select((s) => s.shiftHistory),
    );
    final roleCanViewProfit = ref.watch(
      authNotifierProvider.select(
        (s) => s.session?.role.canViewCostAndProfit ?? false,
      ),
    );
    final canViewProfit =
        roleCanViewProfit || state.profitUnlockedByManagerName != null;
    final isCashier = ref.watch(
      authNotifierProvider.select((s) => s.session?.role == UserRole.cashier),
    );
    final isEnglish = ref.watch(appLanguageProvider) == AppLanguage.en;
    final effectiveSection = isCashier && _section == ReportSection.auditTrail
        ? ReportSection.salesEod
        : _section;
    final selectedDate = state.reportDate ?? DateTime.now();
    final summary = state.dailySummary;
    final auditLogs = state.auditLogs;

    return Column(
      children: [
        Container(
          color: Colors.white,
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
          alignment: Alignment.centerLeft,
          child: PosPillTabBar(
            tabs: [
              PosPillTab(
                key: const Key('reports_section_sales'),
                icon: Icons.analytics_outlined,
                label: isEnglish ? 'Sales & EOD' : 'အရောင်း & EOD',
                selected: effectiveSection == ReportSection.salesEod,
                onTap: () =>
                    setState(() => _section = ReportSection.salesEod),
              ),
              PosPillTab(
                key: const Key('reports_section_z_reports'),
                icon: Icons.fact_check_outlined,
                label: shiftHistory.isNotEmpty
                    ? 'Z-Reports (${shiftHistory.length})'
                    : 'Z-Reports',
                selected: effectiveSection == ReportSection.zReports,
                onTap: () =>
                    setState(() => _section = ReportSection.zReports),
              ),
              if (!isCashier)
                PosPillTab(
                  key: const Key('reports_section_audit'),
                  icon: Icons.policy_outlined,
                  label: auditLogs.isNotEmpty
                      ? (isEnglish
                            ? 'Audit Trail (${auditLogs.length})'
                            : 'လုပ်ဆောင်ချက် (${auditLogs.length})')
                      : (isEnglish ? 'Audit Trail' : 'လုပ်ဆောင်ချက်'),
                  selected: _section == ReportSection.auditTrail,
                  onTap: () =>
                      setState(() => _section = ReportSection.auditTrail),
                ),
            ],
          ),
        ),
        const Divider(height: 1, color: PosColors.border),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: switch (effectiveSection) {
              ReportSection.salesEod => _SalesEodReportTab(
                loading: _loading,
                selectedDate: selectedDate,
                selectedEndDate: state.reportEndDate,
                dateFilter: _eodDateFilter,
                summary: summary,
                isCashier: isCashier,
                canViewProfit: canViewProfit,
                roleCanViewProfit: roleCanViewProfit,
                unlockedByManagerName: state.profitUnlockedByManagerName,
                onPickDate: () => _pickReportDate(selectedDate),
                onDateFilterChanged: _onEodFilterChanged,
                onRefresh: _load,
                onUnlockProfit: _unlockProfit,
                onLockProfit: () => ref
                    .read(inventoryNotifierProvider.notifier)
                    .lockProfitView(),
              ),
              ReportSection.zReports => _ZReportsTab(
                loading: _loading,
                shiftHistory: shiftHistory,
                dateFilter: _zReportDateFilter,
                onDateFilterChanged: (f) =>
                    setState(() => _zReportDateFilter = f),
                onRefresh: _load,
                onOpenShiftReport: _openPastZReport,
              ),
              ReportSection.auditTrail => _AuditTrailTab(
                loading: _loading,
                auditLogs: auditLogs,
                filter: _auditFilter,
                dateFilter: _auditDateFilter,
                onFilterChanged: (f) => setState(() => _auditFilter = f),
                onDateFilterChanged: (f) =>
                    setState(() => _auditDateFilter = f),
                onRefresh: _load,
                isEnglish: isEnglish,
              ),
            },
          ),
        ),
      ],
    );
  }
}

class _SalesEodReportTab extends StatelessWidget {
  const _SalesEodReportTab({
    required this.loading,
    required this.selectedDate,
    required this.selectedEndDate,
    required this.dateFilter,
    required this.summary,
    required this.isCashier,
    required this.canViewProfit,
    required this.roleCanViewProfit,
    required this.unlockedByManagerName,
    required this.onPickDate,
    required this.onDateFilterChanged,
    required this.onRefresh,
    required this.onUnlockProfit,
    required this.onLockProfit,
  });

  final bool loading;
  final DateTime selectedDate;
  final DateTime? selectedEndDate;
  final DateFilterSelection dateFilter;
  final DailySalesSummary? summary;
  final bool isCashier;
  final bool canViewProfit;
  final bool roleCanViewProfit;
  final String? unlockedByManagerName;
  final VoidCallback onPickDate;
  final ValueChanged<DateFilterSelection> onDateFilterChanged;
  final VoidCallback onRefresh;
  final VoidCallback onUnlockProfit;
  final VoidCallback onLockProfit;

  @override
  Widget build(BuildContext context) {
    String fmt(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    final endDate = selectedEndDate;
    final isSingleDay =
        endDate == null ||
        (endDate.year == selectedDate.year &&
            endDate.month == selectedDate.month &&
            endDate.day == selectedDate.day);
    final dateText = isSingleDay
        ? fmt(selectedDate)
        : '${fmt(selectedDate)} → ${fmt(endDate)}';

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: PosColors.border),
            boxShadow: PosShadows.card,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: PosColors.primaryLight,
                      borderRadius: BorderRadius.circular(11),
                    ),
                    child: const Icon(
                      Icons.insert_chart_outlined_rounded,
                      size: 20,
                      color: PosColors.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          dateFilter.preset == DateFilterPreset.today
                              ? 'ယနေ့ အရောင်းအစီရင်ခံစာ'
                              : 'အရောင်းအစီရင်ခံစာ ($dateText)',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: PosColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isCashier
                              ? 'အရောင်း • ငွေပေးချေမှု'
                              : 'အရောင်း • ငွေပေးချေမှု • အမြတ်',
                          style: const TextStyle(
                            fontSize: 12,
                            color: PosColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              DateFilterBar(
                keyPrefix: 'eod_date',
                allowAll: false,
                value: dateFilter,
                onChanged: onDateFilterChanged,
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    key: const Key('eod_date_picker_button'),
                    onPressed: loading ? null : onPickDate,
                    icon: const Icon(Icons.calendar_today_outlined, size: 15),
                    label: Text(dateText),
                  ),
                  OutlinedButton.icon(
                    onPressed: loading ? null : onRefresh,
                    icon: const Icon(Icons.refresh, size: 17),
                    label: const Text('ပြန်စစ်မည်'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        if (loading && summary == null)
          const Padding(
            padding: EdgeInsets.all(32),
            child: Center(child: CircularProgressIndicator()),
          )
        else ...[
          if (summary != null) ...[
            _HeroRevenueCard(
              summary: summary!,
              dateLabel: dateText,
              canViewProfit: canViewProfit,
              showProfit: !isCashier,
              onUnlockProfit: onUnlockProfit,
            ),
            const SizedBox(height: 12),
          ],
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final cols = width >= 980
                  ? 5
                  : width >= 620
                  ? 3
                  : 2;
              const spacing = 10.0;
              final cardWidth = ((width - spacing * (cols - 1)) / cols)
                  .floorToDouble();
              return Wrap(
                spacing: spacing,
                runSpacing: spacing,
                children: [
                  _MetricCard(
                    width: cardWidth,
                    icon: Icons.receipt_long_outlined,
                    label: 'အရောင်းအရေအတွက်',
                    value: '${summary?.saleCount ?? 0} ကြိမ်',
                    color: PosColors.primary,
                  ),
                  _MetricCard(
                    width: cardWidth,
                    icon: Icons.payments_outlined,
                    label: 'စုစုပေါင်း ရောင်းရငွေ',
                    value: formatMmk(summary?.totalAmount ?? 0),
                    color: PosColors.primary,
                  ),
                  _MetricCard(
                    width: cardWidth,
                    icon: Icons.local_offer_outlined,
                    label: 'လျှော့ဈေး စုစုပေါင်း',
                    value: formatMmk(summary?.discountAmount ?? 0),
                    color: PosColors.warning,
                  ),
                  _MetricCard(
                    width: cardWidth,
                    icon: Icons.account_balance_wallet_outlined,
                    label: 'လက်ခံရရှိငွေ',
                    value: formatMmk(summary?.paidAmount ?? 0),
                    color: PosColors.success,
                  ),
                  _MetricCard(
                    width: cardWidth,
                    icon: Icons.credit_card_outlined,
                    label: 'အကြွေးကျန်ငွေ',
                    value: formatMmk(summary?.creditAmount ?? 0),
                    color: PosColors.danger,
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          if (summary != null) ...[
            const SizedBox(height: 8),
            _SectionTitle(
              isCashier
                  ? 'End-of-Day အသေးစိတ် (ငွေပေးချေမှု)'
                  : 'End-of-Day အသေးစိတ် (ငွေပေးချေမှု • အမြတ် • အရောင်းရဆုံး)',
            ),
            const SizedBox(height: 10),
            _PaymentBreakdownCard(summary: summary!),
            if (!isCashier) ...[
              const SizedBox(height: 12),
              _ProfitSummaryCard(
                summary: summary!,
                canViewProfit: canViewProfit,
                unlockedByManagerName: unlockedByManagerName,
                roleCanViewProfit: roleCanViewProfit,
                onUnlockProfit: onUnlockProfit,
                onLockProfit: onLockProfit,
              ),
              const SizedBox(height: 12),
              _TopSellingCard(
                products: summary!.topSellingProducts,
                canViewProfit: canViewProfit,
              ),
            ],
          ],
        ],
      ],
    );
  }
}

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

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 4,
          height: 18,
          margin: const EdgeInsets.only(top: 2),
          decoration: BoxDecoration(
            color: PosColors.primary,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 15.5,
              fontWeight: FontWeight.w700,
              color: PosColors.textPrimary,
              height: 1.3,
            ),
          ),
        ),
      ],
    );
  }
}

class _TabHeader extends StatelessWidget {
  const _TabHeader({
    required this.icon,
    required this.title,
    required this.loading,
    required this.onRefresh,
  });

  final IconData icon;
  final String title;
  final bool loading;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: PosColors.primaryLight,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 19, color: PosColors.primary),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w700,
                color: PosColors.textPrimary,
                height: 1.3,
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        OutlinedButton.icon(
          onPressed: loading ? null : onRefresh,
          icon: const Icon(Icons.refresh, size: 17),
          label: const Text('ပြန်စစ်မည်'),
          style: OutlinedButton.styleFrom(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
          ),
        ),
      ],
    );
  }
}

class _EmptyStateCard extends StatelessWidget {
  const _EmptyStateCard({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 28),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: PosColors.border),
      ),
      child: Column(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: const BoxDecoration(
              color: PosColors.surfaceMuted,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, size: 24, color: PosColors.textMuted),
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
      ),
    );
  }
}

class _MetricCard extends StatelessWidget {
  const _MetricCard({
    required this.width,
    required this.icon,
    required this.label,
    required this.value,
    required this.color,
  });

  final double width;
  final IconData icon;
  final String label;
  final String value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: width,
      child: Container(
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
            Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(9),
              ),
              child: Icon(icon, size: 17, color: color),
            ),
            const SizedBox(height: 8),
            Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                color: PosColors.textSecondary,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 4),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                maxLines: 1,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Color _auditBadgeBgColor(AuditActionType action) {
  return switch (action) {
    AuditActionType.saleVoided ||
    AuditActionType.saleRefunded ||
    AuditActionType.cashOut => PosColors.danger.withValues(alpha: 0.1),
    AuditActionType.stockAdjusted => PosColors.warning.withValues(alpha: 0.12),
    AuditActionType.cashIn ||
    AuditActionType.shiftOpened ||
    AuditActionType.shiftClosed ||
    AuditActionType.creditRepayment => PosColors.success.withValues(
      alpha: 0.12,
    ),
    _ => PosColors.primaryLight,
  };
}

Color _auditBadgeTextColor(AuditActionType action) {
  return switch (action) {
    AuditActionType.saleVoided ||
    AuditActionType.saleRefunded ||
    AuditActionType.cashOut => PosColors.danger,
    AuditActionType.stockAdjusted => PosColors.warning,
    AuditActionType.cashIn ||
    AuditActionType.shiftOpened ||
    AuditActionType.shiftClosed ||
    AuditActionType.creditRepayment => PosColors.success,
    _ => PosColors.primary,
  };
}

class _ClosedShiftTile extends StatelessWidget {
  const _ClosedShiftTile({required this.shift, required this.onTap});

  final ShiftRecord shift;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final variance = shift.varianceAmount ?? 0;
    final Color varColor = variance == 0
        ? PosColors.success
        : (variance > 0 ? const Color(0xFF0284C7) : PosColors.danger);
    final String varText = variance == 0
        ? 'ကိုက်ညီ (0)'
        : (variance > 0
              ? 'Over +${formatMmk(variance)}'
              : 'Short ${formatMmk(variance)}');

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: PosColors.border),
        boxShadow: PosShadows.subtle,
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          key: Key('closed_shift_${shift.id}'),
          onTap: onTap,
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(width: 3.5, color: varColor),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: PosColors.primaryLight,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.fact_check_outlined,
                    size: 19,
                    color: PosColors.primary,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${formatDateTime(shift.openedAt)} → ${shift.closedAt != null ? formatDateTime(shift.closedAt!) : '-'}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: PosColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'ပိတ်သူ: ${shift.closedByName ?? shift.openedByName}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: PosColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Expected: ${formatMmk(shift.expectedCash ?? 0)}'
                        ' • Actual: ${formatMmk(shift.actualCash ?? 0)}',
                        style: const TextStyle(
                          fontSize: 12,
                          color: PosColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: varColor.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          varText,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                            color: varColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: PosColors.textMuted,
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

class _HeroRevenueCard extends StatelessWidget {
  const _HeroRevenueCard({
    required this.summary,
    required this.dateLabel,
    required this.canViewProfit,
    required this.showProfit,
    required this.onUnlockProfit,
  });

  final DailySalesSummary summary;
  final String dateLabel;
  final bool canViewProfit;
  final bool showProfit;
  final VoidCallback onUnlockProfit;

  @override
  Widget build(BuildContext context) {
    final english = appLanguageListenable.value == AppLanguage.en;
    final avgBasket = summary.saleCount > 0
        ? (summary.totalAmount / summary.saleCount).round()
        : 0;

    return Container(
      key: const Key('eod_hero_revenue_card'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        gradient: PosGradients.primary,
        borderRadius: BorderRadius.circular(18),
        boxShadow: PosShadows.primaryGlow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.calendar_today_outlined,
                      size: 12,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      dateLabel,
                      style: const TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
              const Spacer(),
              if (showProfit && canViewProfit)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '${english ? 'Margin' : 'အမြတ်'} ${summary.profitMarginPercent.toStringAsFixed(1)}%',
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                      color: Colors.white,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            english ? 'Total Sales Revenue' : 'စုစုပေါင်း ရောင်းရငွေ',
            style: TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
              color: Colors.white.withValues(alpha: 0.86),
            ),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              formatMmk(summary.totalAmount),
              style: const TextStyle(
                fontSize: 28,
                fontWeight: FontWeight.w800,
                letterSpacing: -0.5,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _HeroGlassPill(
                icon: Icons.receipt_long_outlined,
                label: english ? 'Sales' : 'အရောင်း',
                value: '${summary.saleCount} ကြိမ်',
              ),
              _HeroGlassPill(
                icon: Icons.shopping_basket_outlined,
                label: english ? 'Avg Basket' : 'ပျမ်းမျှတန်ဖိုး',
                value: formatMmk(avgBasket),
              ),
              if (showProfit)
                canViewProfit
                    ? _HeroGlassPill(
                        icon: Icons.trending_up_rounded,
                        label: english ? 'Net Profit' : 'အသားတင်အမြတ်',
                        value: formatMmk(summary.grossProfitAmount),
                      )
                    : Material(
                        color: Colors.white.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(11),
                        child: InkWell(
                          onTap: onUnlockProfit,
                          borderRadius: BorderRadius.circular(11),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 11,
                              vertical: 8,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.lock_outline,
                                  size: 15,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  english
                                      ? 'Unlock Profit'
                                      : 'အမြတ်ကြည့်ရန် PIN',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
              else
                _HeroGlassPill(
                  icon: Icons.account_balance_wallet_outlined,
                  label: english ? 'Collected' : 'လက်ခံရရှိငွေ',
                  value: formatMmk(summary.paidAmount),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroGlassPill extends StatelessWidget {
  const _HeroGlassPill({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: Colors.white.withValues(alpha: 0.18)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: Colors.white.withValues(alpha: 0.92)),
          const SizedBox(width: 7),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                label,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w600,
                  color: Colors.white.withValues(alpha: 0.82),
                ),
              ),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _PaymentBreakdownCard extends StatelessWidget {
  const _PaymentBreakdownCard({required this.summary});

  final DailySalesSummary summary;

  @override
  Widget build(BuildContext context) {
    final total = summary.totalAmount > 0 ? summary.totalAmount : 1;
    final cashFlex = (summary.cashAmount * 100 / total).round().clamp(0, 100);
    final digitalFlex = (summary.digitalPayAmount * 100 / total).round().clamp(
      0,
      100,
    );
    final creditFlex = (summary.creditAmount * 100 / total).round().clamp(
      0,
      100,
    );

    return Container(
      key: const Key('eod_payment_breakdown_card'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: PosColors.border),
        boxShadow: PosShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _CardHeader(
            icon: Icons.pie_chart_outline_rounded,
            title: 'ငွေပေးချေမှုအမျိုးအစားအလိုက် (Cash vs Digital Pay)',
          ),
          const SizedBox(height: 12),
          if (summary.totalAmount > 0) ...[
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                height: 10,
                child: Row(
                  children: [
                    if (cashFlex > 0)
                      Expanded(
                        flex: cashFlex,
                        child: Container(color: PosColors.success),
                      ),
                    if (digitalFlex > 0)
                      Expanded(
                        flex: digitalFlex,
                        child: Container(color: const Color(0xFF0284C7)),
                      ),
                    if (creditFlex > 0)
                      Expanded(
                        flex: creditFlex,
                        child: Container(color: PosColors.danger),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
          _BreakdownRow(
            label: 'ငွေသား (Cash)',
            value: formatMmk(summary.cashAmount),
            color: PosColors.success,
            dot: true,
            percent: summary.totalAmount > 0 ? '$cashFlex%' : null,
          ),
          _BreakdownRow(
            label: 'Digital Pay (Wallet / Card / Bank)',
            value: formatMmk(summary.digitalPayAmount),
            color: const Color(0xFF0284C7),
            dot: true,
            percent: summary.totalAmount > 0 ? '$digitalFlex%' : null,
          ),
          if (summary.mobileWalletAmount > 0)
            _BreakdownRow(
              label: '  • Mobile Wallet (KBZPay/Wave)',
              value: formatMmk(summary.mobileWalletAmount),
              color: PosColors.textSecondary,
            ),
          if (summary.cardAmount > 0)
            _BreakdownRow(
              label: '  • ကတ် (Card)',
              value: formatMmk(summary.cardAmount),
              color: PosColors.textSecondary,
            ),
          if (summary.bankTransferAmount > 0)
            _BreakdownRow(
              label: '  • ဘဏ်လွှဲ (Bank Transfer)',
              value: formatMmk(summary.bankTransferAmount),
              color: PosColors.textSecondary,
            ),
          _BreakdownRow(
            label: 'အကြွေး (Credit)',
            value: formatMmk(summary.creditAmount),
            color: PosColors.danger,
            dot: true,
            percent: summary.totalAmount > 0 ? '$creditFlex%' : null,
          ),
        ],
      ),
    );
  }
}

class _CardHeader extends StatelessWidget {
  const _CardHeader({required this.icon, required this.title});

  final IconData icon;
  final String title;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: PosColors.surfaceMuted,
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 16, color: PosColors.primary),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 5),
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: PosColors.textPrimary,
                height: 1.3,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _ProfitSummaryCard extends StatelessWidget {
  const _ProfitSummaryCard({
    required this.summary,
    required this.canViewProfit,
    required this.roleCanViewProfit,
    required this.onUnlockProfit,
    required this.onLockProfit,
    this.unlockedByManagerName,
  });

  final DailySalesSummary summary;
  final bool canViewProfit;
  final bool roleCanViewProfit;
  final String? unlockedByManagerName;
  final VoidCallback onUnlockProfit;
  final VoidCallback onLockProfit;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('eod_profit_card'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: canViewProfit ? PosColors.primary : PosColors.border,
        ),
        boxShadow: PosShadows.card,
      ),
      child: !canViewProfit
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const _CardHeader(
                      icon: Icons.lock_outline,
                      title: 'အရင်းဈေး နှင့် အသားတင်အမြတ် (Profit)',
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                const Text(
                  'Cashier အကောင့်ဖြင့် ကြည့်ရှုခွင့် ကန့်သတ်ထားပါသည်။ Manager/Owner PIN ဖြင့် ဖွင့်ကြည့်နိုင်ပါသည်။',
                  style: TextStyle(
                    fontSize: 12,
                    color: PosColors.textSecondary,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 12),
                FilledButton.icon(
                  key: const Key('unlock_profit_pin_button'),
                  onPressed: onUnlockProfit,
                  icon: const Icon(Icons.verified_user_outlined, size: 17),
                  label: const Text('Manager PIN ဖြင့် ကြည့်ရှုမည်'),
                ),
              ],
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Expanded(
                      child: _CardHeader(
                        icon: Icons.trending_up_rounded,
                        title: 'အရင်းဈေး နှင့် အသားတင်အမြတ် (Profit)',
                      ),
                    ),
                    if (!roleCanViewProfit && unlockedByManagerName != null)
                      TextButton.icon(
                        key: const Key('lock_profit_button'),
                        onPressed: onLockProfit,
                        icon: const Icon(Icons.lock_outline, size: 16),
                        label: Text('ပြန်ပိတ် ($unlockedByManagerName)'),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                _BreakdownRow(
                  label: 'အသားတင် ရောင်းရငွေ (အခွန်မပါ)',
                  value: formatMmk(summary.netRevenueExclTax),
                  color: PosColors.textPrimary,
                ),
                _BreakdownRow(
                  label: '(-) စုစုပေါင်း အရင်းငွေ (Cost)',
                  value: formatMmk(summary.totalCostAmount),
                  color: PosColors.warning,
                ),
                const Divider(height: 14),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color:
                        (summary.grossProfitAmount >= 0
                                ? PosColors.success
                                : PosColors.danger)
                            .withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                      color:
                          (summary.grossProfitAmount >= 0
                                  ? PosColors.success
                                  : PosColors.danger)
                              .withValues(alpha: 0.25),
                    ),
                  ),
                  child: _BreakdownRow(
                    label:
                        'အသားတင်အမြတ် (Profit • ${summary.profitMarginPercent.toStringAsFixed(1)}%)',
                    value: formatMmk(summary.grossProfitAmount),
                    color: summary.grossProfitAmount >= 0
                        ? PosColors.success
                        : PosColors.danger,
                    isBold: true,
                  ),
                ),
                if (summary.cashOutExpenses > 0)
                  _BreakdownRow(
                    label: 'ဆိုင်အသေးသုံး (Cash Out)',
                    value: '-${formatMmk(summary.cashOutExpenses)}',
                    color: PosColors.danger,
                  ),
              ],
            ),
    );
  }
}

class _TopSellingCard extends StatelessWidget {
  const _TopSellingCard({required this.products, required this.canViewProfit});

  final List<TopSellingProduct> products;
  final bool canViewProfit;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const Key('eod_top_selling_card'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: PosColors.border),
        boxShadow: PosShadows.card,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _CardHeader(
            icon: Icons.local_fire_department_outlined,
            title: 'အရောင်းရဆုံး ပစ္စည်းများ (Top Selling)',
          ),
          const SizedBox(height: 10),
          if (products.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text(
                'ယနေ့ အရောင်းမှတ်တမ်း မရှိသေးပါ။',
                style: TextStyle(fontSize: 13, color: PosColors.textSecondary),
              ),
            )
          else
            ...List.generate(products.length, (i) {
              final p = products[i];
              final maxRev = products.fold<int>(
                1,
                (m, e) => e.revenueAmount > m ? e.revenueAmount : m,
              );
              final ratio = (p.revenueAmount / maxRev).clamp(0.05, 1.0);
              final Color badgeBg = switch (i) {
                0 => const Color(0xFFF59E0B),
                1 => const Color(0xFF64748B),
                2 => const Color(0xFFB45309),
                _ => PosColors.primaryLight,
              };
              final Color badgeFg = i < 3 ? Colors.white : PosColors.primaryDark;

              return Padding(
                padding: EdgeInsets.only(top: i == 0 ? 2 : 10, bottom: 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 28,
                          height: 28,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: badgeBg,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            '#${i + 1}',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: badgeFg,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                p.productName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: PosColors.textPrimary,
                                ),
                              ),
                              Text(
                                '${formatQty(p.qtySold)} ${p.unitName} ရောင်းရ',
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
                              formatMmk(p.revenueAmount),
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: PosColors.primaryDark,
                              ),
                            ),
                            if (canViewProfit)
                              Text(
                                'အမြတ် ${formatMmk(p.profitAmount)}',
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: PosColors.success,
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(999),
                      child: LinearProgressIndicator(
                        value: ratio,
                        minHeight: 6,
                        backgroundColor: PosColors.surfaceMuted,
                        valueColor: AlwaysStoppedAnimation<Color>(
                          i == 0 ? const Color(0xFFF59E0B) : PosColors.primary,
                        ),
                      ),
                    ),
                    if (i != products.length - 1)
                      const Padding(
                        padding: EdgeInsets.only(top: 10),
                        child: Divider(height: 1, color: PosColors.border),
                      ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }
}

class _BreakdownRow extends StatelessWidget {
  const _BreakdownRow({
    required this.label,
    required this.value,
    required this.color,
    this.isBold = false,
    this.dot = false,
    this.percent,
  });

  final String label;
  final String value;
  final Color color;
  final bool isBold;
  final bool dot;
  final String? percent;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          if (dot) ...[
            Container(
              width: 8,
              height: 8,
              decoration: BoxDecoration(color: color, shape: BoxShape.circle),
            ),
            const SizedBox(width: 7),
          ],
          Expanded(
            child: Text(
              label,
              style: TextStyle(
                fontSize: isBold ? 13.5 : 13,
                fontWeight: isBold ? FontWeight.w700 : FontWeight.w500,
                color: PosColors.textPrimary,
                height: 1.3,
              ),
            ),
          ),
          const SizedBox(width: 8),
          if (percent != null) ...[
            Text(
              percent!,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: PosColors.textMuted,
              ),
            ),
            const SizedBox(width: 8),
          ],
          Text(
            value,
            style: TextStyle(
              fontSize: isBold ? 14.5 : 13,
              fontWeight: isBold ? FontWeight.w800 : FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}
