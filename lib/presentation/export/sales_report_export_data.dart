import '../../domain/entities/inventory_entities.dart';

/// Immutable payload describing a Sales & EOD report ready for PDF or Excel export.
class SalesReportExportData {
  const SalesReportExportData({
    required this.shopName,
    required this.counterName,
    required this.startDate,
    this.endDate,
    required this.summary,
    required this.includeProfit,
    required this.includeTopSelling,
    required this.isEnglish,
    required this.generatedAt,
    this.generatedBy,
  });

  final String shopName;
  final String counterName;
  final DateTime startDate;
  final DateTime? endDate;
  final DailySalesSummary summary;
  final bool includeProfit;
  final bool includeTopSelling;
  final bool isEnglish;
  final DateTime generatedAt;
  final String? generatedBy;

  bool get isSingleDay {
    final end = endDate;
    return end == null ||
        (end.year == startDate.year &&
            end.month == startDate.month &&
            end.day == startDate.day);
  }

  static String formatIsoDate(DateTime d) {
    final y = d.year.toString().padLeft(4, '0');
    final m = d.month.toString().padLeft(2, '0');
    final day = d.day.toString().padLeft(2, '0');
    return '$y-$m-$day';
  }

  String get dateRangeLabel => isSingleDay
      ? formatIsoDate(startDate)
      : '${formatIsoDate(startDate)} → ${formatIsoDate(endDate!)}';

  String get fileBaseName => isSingleDay
      ? 'sales_report_${formatIsoDate(startDate)}'
      : 'sales_report_${formatIsoDate(startDate)}_to_${formatIsoDate(endDate!)}';
}
