import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../l10n/ui.dart';

import '../../domain/entities/audit_entities.dart';
import '../../domain/entities/inventory_entities.dart';
import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/shift_entities.dart';
import '../export/sales_report_export_data.dart';
import '../export/sales_report_exporter.dart';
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

part 'reports/sales_eod_report_tab.dart';
part 'reports/z_reports_and_audit_tabs.dart';
part 'reports/report_cards.dart';

/// Focused sub-sections within [ReportsView] so financial reports, Z-report
/// history, and audit trail logs do not clutter a single scroll view.
enum ReportSection { salesEod, zReports, auditTrail }

enum _AuditFilter {
  all,
  salesAndCash,
  stockAndPo,
  staff,
}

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
  String _auditSearch = '';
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

  Future<void> _openExportDialog({
    required DailySalesSummary summary,
    required DateTime selectedDate,
    required DateTime? selectedEndDate,
    required bool isCashier,
    required bool canViewProfit,
    required bool isEnglish,
  }) async {
    final session = ref.read(authNotifierProvider).session;
    final data = SalesReportExportData(
      shopName: session?.shop.name ?? 'Corner Shop POS',
      counterName: session?.counter.name ?? '',
      startDate: selectedDate,
      endDate: selectedEndDate,
      summary: summary,
      includeProfit: !isCashier && canViewProfit,
      includeTopSelling: !isCashier,
      isEnglish: isEnglish,
      generatedAt: DateTime.now(),
      generatedBy: session?.fullName,
    );
    await showSalesReportExportDialog(context, data: data);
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
                isEnglish: isEnglish,
                onPickDate: () => _pickReportDate(selectedDate),
                onDateFilterChanged: _onEodFilterChanged,
                onRefresh: _load,
                onExport: summary == null
                    ? null
                    : () => _openExportDialog(
                        summary: summary,
                        selectedDate: selectedDate,
                        selectedEndDate: state.reportEndDate,
                        isCashier: isCashier,
                        canViewProfit: canViewProfit,
                        isEnglish: isEnglish,
                      ),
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
                searchQuery: _auditSearch,
                dateFilter: _auditDateFilter,
                onFilterChanged: (f) => setState(() => _auditFilter = f),
                onSearchChanged: (q) => setState(() => _auditSearch = q),
                onDateFilterChanged: (f) =>
                    setState(() => _auditDateFilter = f),
                onResetFilters: () => setState(() {
                  _auditFilter = _AuditFilter.all;
                  _auditSearch = '';
                  _auditDateFilter = const DateFilterSelection.all();
                }),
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
