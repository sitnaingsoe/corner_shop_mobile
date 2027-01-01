part of '../reports_screen.dart';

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
    super.key,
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
              if (summary.revenueChangePercent != null) ...[
                Builder(
                  builder: (_) {
                    final pct = summary.revenueChangePercent!;
                    final up = pct >= 0;
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: (up ? PosColors.success : PosColors.danger)
                            .withValues(alpha: 0.28),
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${up ? '+' : ''}${pct.toStringAsFixed(0)}% ${up ? '↑' : '↓'}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(width: 6),
              ],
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

class _SalesTrendChartCard extends StatelessWidget {
  const _SalesTrendChartCard({
    required this.points,
    required this.isSingleDay,
    required this.english,
  });

  final List<SalesTrendPoint> points;
  final bool isSingleDay;
  final bool english;

  String _compactMmk(int amount) {
    if (amount >= 1000000) {
      return '${(amount / 1000000).toStringAsFixed(1)}M';
    }
    if (amount >= 1000) {
      return '${(amount / 1000).round()}k';
    }
    return amount == 0 ? '' : '$amount';
  }

  @override
  Widget build(BuildContext context) {
    final maxAmount = points.fold<int>(
      0,
      (m, p) => p.amount > m ? p.amount : m,
    );
    if (maxAmount <= 0) return const SizedBox.shrink();

    final peak = points.reduce((a, b) => a.amount >= b.amount ? a : b);

    return Container(
      key: const Key('eod_sales_trend_card'),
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
          Row(
            children: [
              Expanded(
                child: _CardHeader(
                  icon: Icons.bar_chart_rounded,
                  title: isSingleDay
                      ? (english
                            ? 'Sales Trend by Hour'
                            : 'နာရီအလိုက် အရောင်းတက်ကျမှု')
                      : (english
                            ? 'Sales Trend by Day'
                            : 'နေ့ရက်အလိုက် အရောင်းတက်ကျမှု'),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: PosColors.primarySoft,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  english
                      ? 'Peak ${peak.label}: ${formatMmk(peak.amount)}'
                      : 'အများဆုံး ${peak.label}: ${formatMmk(peak.amount)}',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: PosColors.primaryDark,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          SizedBox(
            height: 136,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final p in points)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 3),
                      child: Tooltip(
                        message:
                            '${p.label}: ${formatMmk(p.amount)} (${p.saleCount})',
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            Text(
                              _compactMmk(p.amount),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: p.amount == maxAmount
                                    ? FontWeight.w800
                                    : FontWeight.w600,
                                color: p.amount == maxAmount
                                    ? PosColors.primary
                                    : PosColors.textMuted,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Container(
                              height: p.amount <= 0
                                  ? 4
                                  : ((p.amount / maxAmount) * 84)
                                        .clamp(8.0, 84.0),
                              decoration: BoxDecoration(
                                color: p.amount <= 0
                                    ? PosColors.surfaceMuted
                                    : p.amount == maxAmount
                                    ? PosColors.primary
                                    : PosColors.primary.withValues(alpha: 0.48),
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              p.label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w600,
                                color: PosColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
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
    final english = appLanguageListenable.value == AppLanguage.en;
    final netRev = summary.netRevenueExclTax;
    final cogs = summary.totalCostAmount;
    final grossProfit = summary.grossProfitAmount;
    final expenses = summary.cashOutExpenses;
    final trueNetProfit = summary.netProfitAfterExpenses;
    final cogsRatio = summary.costRatioPercent;
    final expRatio = summary.expenseRatioPercent;
    final netMargin = summary.netProfitMarginPercent;
    final avgCostPerSale = summary.saleCount > 0
        ? (cogs / summary.saleCount).round()
        : 0;
    final avgNetProfitPerSale = summary.saleCount > 0
        ? (trueNetProfit / summary.saleCount).round()
        : 0;

    final cogsFlex = netRev > 0
        ? ((cogs * 100) / netRev).round().clamp(0, 100)
        : 0;
    final expFlex = netRev > 0
        ? ((expenses * 100) / netRev).round().clamp(0, 100 - cogsFlex)
        : 0;
    final profitFlex = (100 - cogsFlex - expFlex).clamp(0, 100);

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
                const _CardHeader(
                  icon: Icons.lock_outline,
                  title: 'အရင်းဈေး နှင့် အသားတင်အမြတ် (Profit)',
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
                    Expanded(
                      child: _CardHeader(
                        icon: Icons.trending_up_rounded,
                        title: english
                            ? 'Cost & Net Profit (P&L)'
                            : 'အရင်းဈေး နှင့် အသားတင်အမြတ် (P&L)',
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
                if (netRev > 0) ...[
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(999),
                    child: SizedBox(
                      height: 10,
                      child: Row(
                        children: [
                          if (cogsFlex > 0)
                            Expanded(
                              flex: cogsFlex,
                              child: Container(color: PosColors.warning),
                            ),
                          if (expFlex > 0)
                            Expanded(
                              flex: expFlex,
                              child: Container(color: PosColors.danger),
                            ),
                          if (profitFlex > 0)
                            Expanded(
                              flex: profitFlex,
                              child: Container(
                                color: trueNetProfit >= 0
                                    ? PosColors.success
                                    : PosColors.danger,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      _PnlLegendDot(
                        color: PosColors.warning,
                        label:
                            '${english ? 'COGS' : 'အရင်း'} ${cogsRatio.toStringAsFixed(1)}%',
                      ),
                      if (expenses > 0)
                        _PnlLegendDot(
                          color: PosColors.danger,
                          label:
                              '${english ? 'Expenses' : 'အသုံးစရိတ်'} ${expRatio.toStringAsFixed(1)}%',
                        ),
                      _PnlLegendDot(
                        color: trueNetProfit >= 0
                            ? PosColors.success
                            : PosColors.danger,
                        label:
                            '${english ? 'Net Profit' : 'အသားတင်အမြတ်'} ${netMargin.toStringAsFixed(1)}%',
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                _BreakdownRow(
                  label: english ? 'Gross Sales' : 'စုစုပေါင်း ရောင်းရငွေ (Gross)',
                  value: formatMmk(summary.subtotalAmount),
                  color: PosColors.textPrimary,
                ),
                if (summary.discountAmount > 0)
                  _BreakdownRow(
                    label: english ? '(-) Discounts' : '(-) လျှော့ဈေး',
                    value: '-${formatMmk(summary.discountAmount)}',
                    color: PosColors.warning,
                  ),
                if (summary.taxAmount > 0)
                  _BreakdownRow(
                    label: english ? '(-) Tax' : '(-) အခွန်',
                    value: '-${formatMmk(summary.taxAmount)}',
                    color: PosColors.textSecondary,
                  ),
                _BreakdownRow(
                  label: english
                      ? '= Net Revenue (excl. tax)'
                      : '= အသားတင် ရောင်းရငွေ (အခွန်မပါ)',
                  value: formatMmk(netRev),
                  color: PosColors.textPrimary,
                  isBold: true,
                ),
                _BreakdownRow(
                  label: english
                      ? '(-) Cost of Goods / COGS (${cogsRatio.toStringAsFixed(1)}%)'
                      : '(-) ကုန်ပစ္စည်း အရင်း (COGS • ${cogsRatio.toStringAsFixed(1)}%)',
                  value: '-${formatMmk(cogs)}',
                  color: PosColors.warning,
                ),
                const Divider(height: 14),
                _BreakdownRow(
                  label: english
                      ? '= Gross Profit (${summary.profitMarginPercent.toStringAsFixed(1)}%)'
                      : '= အကြမ်းအမြတ် (Gross • ${summary.profitMarginPercent.toStringAsFixed(1)}%)',
                  value: formatMmk(grossProfit),
                  color: grossProfit >= 0
                      ? PosColors.primary
                      : PosColors.danger,
                  isBold: true,
                ),
                _BreakdownRow(
                  label: english
                      ? '(-) Operating Expenses / Cash Out'
                      : '(-) ဆိုင်အသုံးစရိတ် (Cash Out)',
                  value: expenses > 0 ? '-${formatMmk(expenses)}' : formatMmk(0),
                  color: expenses > 0
                      ? PosColors.danger
                      : PosColors.textSecondary,
                ),
                const SizedBox(height: 8),
                Container(
                  key: const Key('eod_true_net_profit_box'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color:
                        (trueNetProfit >= 0
                                ? PosColors.success
                                : PosColors.danger)
                            .withValues(alpha: 0.1),
                    borderRadius: BorderRadius.circular(11),
                    border: Border.all(
                      color:
                          (trueNetProfit >= 0
                                  ? PosColors.success
                                  : PosColors.danger)
                              .withValues(alpha: 0.3),
                    ),
                  ),
                  child: _BreakdownRow(
                    label: english
                        ? 'Net Profit (${netMargin.toStringAsFixed(1)}%)'
                        : 'အသားတင်အမြတ် (Net • ${netMargin.toStringAsFixed(1)}%)',
                    value: formatMmk(trueNetProfit),
                    color: trueNetProfit >= 0
                        ? PosColors.success
                        : PosColors.danger,
                    isBold: true,
                  ),
                ),
                if (summary.saleCount > 0) ...[
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 12,
                    runSpacing: 4,
                    children: [
                      Text(
                        english
                            ? 'Avg cost/sale: ${formatMmk(avgCostPerSale)}'
                            : 'ပျမ်းမျှ ၁ ဘောင်ချာ အရင်း: ${formatMmk(avgCostPerSale)}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: PosColors.textSecondary,
                        ),
                      ),
                      Text(
                        english
                            ? 'Avg net profit/sale: ${formatMmk(avgNetProfitPerSale)}'
                            : 'ပျမ်းမျှ ၁ ဘောင်ချာ အမြတ်: ${formatMmk(avgNetProfitPerSale)}',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: avgNetProfitPerSale >= 0
                              ? PosColors.success
                              : PosColors.danger,
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
    );
  }
}

class _PnlLegendDot extends StatelessWidget {
  const _PnlLegendDot({required this.color, required this.label});

  final Color color;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 5),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: PosColors.textSecondary,
          ),
        ),
      ],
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
                        backgroundColor: PosColors.surfaceMutedOf(context),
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
