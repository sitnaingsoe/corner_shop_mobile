part of '../reports_screen.dart';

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
    required this.isEnglish,
    required this.onPickDate,
    required this.onDateFilterChanged,
    required this.onRefresh,
    required this.onExport,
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
  final bool isEnglish;
  final VoidCallback onPickDate;
  final ValueChanged<DateFilterSelection> onDateFilterChanged;
  final VoidCallback onRefresh;
  final VoidCallback? onExport;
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
                  FilledButton.icon(
                    key: const Key('eod_export_button'),
                    onPressed: loading ? null : onExport,
                    icon: const Icon(Icons.ios_share_rounded, size: 16),
                    label: Text(
                      isEnglish ? 'PDF / Excel' : 'PDF / Excel ထုတ်မည်',
                    ),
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
                  ? 6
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
                    key: const Key('eod_avg_basket_card'),
                    width: cardWidth,
                    icon: Icons.shopping_bag_outlined,
                    label: isEnglish ? 'Avg. Basket' : 'ပျမ်းမျှ ၁ ဘောင်ချာ',
                    value: formatMmk(summary?.avgBasketAmount ?? 0),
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
                  _MetricCard(
                    key: const Key('eod_expenditure_card'),
                    width: cardWidth,
                    icon: Icons.outbox_outlined,
                    label: isEnglish ? 'Expenditure' : 'အသုံးစရိတ်',
                    value: formatMmk(summary?.cashOutExpenses ?? 0),
                    color: PosColors.danger,
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          if (summary != null) ...[
            if (summary!.trendPoints.any((p) => p.amount > 0)) ...[
              _SalesTrendChartCard(
                points: summary!.trendPoints,
                isSingleDay: isSingleDay,
                english: isEnglish,
              ),
              const SizedBox(height: 12),
            ],
            const SizedBox(height: 4),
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
