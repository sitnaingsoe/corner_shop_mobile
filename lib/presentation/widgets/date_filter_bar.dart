import '../l10n/app_language.dart';
import '../l10n/ui.dart';

import '../theme/pos_theme.dart';

enum DateFilterPreset {
  all('အားလုံး'),
  today('ယနေ့'),
  yesterday('မနေ့က'),
  last7Days('၇ ရက်'),
  last30Days('၃၀ ရက်'),
  custom('ရက်ရွေးမည်');

  const DateFilterPreset(this.label);
  final String label;
}

class DateFilterSelection {
  const DateFilterSelection._({required this.preset, this.customRange});

  const DateFilterSelection.all() : this._(preset: DateFilterPreset.all);

  const DateFilterSelection.today() : this._(preset: DateFilterPreset.today);

  const DateFilterSelection.yesterday()
    : this._(preset: DateFilterPreset.yesterday);

  const DateFilterSelection.last7Days()
    : this._(preset: DateFilterPreset.last7Days);

  const DateFilterSelection.last30Days()
    : this._(preset: DateFilterPreset.last30Days);

  const DateFilterSelection.custom(DateTimeRange range)
    : this._(preset: DateFilterPreset.custom, customRange: range);

  final DateFilterPreset preset;
  final DateTimeRange? customRange;

  bool get isActive => preset != DateFilterPreset.all;

  static DateTime _dayOnly(DateTime dt) {
    final local = dt.toLocal();
    return DateTime(local.year, local.month, local.day);
  }

  DateTimeRange? resolveRange({DateTime? now}) {
    final today = _dayOnly(now ?? DateTime.now());
    return switch (preset) {
      DateFilterPreset.all => null,
      DateFilterPreset.today => DateTimeRange(start: today, end: today),
      DateFilterPreset.yesterday => () {
        final y = today.subtract(const Duration(days: 1));
        return DateTimeRange(start: y, end: y);
      }(),
      DateFilterPreset.last7Days => DateTimeRange(
        start: today.subtract(const Duration(days: 6)),
        end: today,
      ),
      DateFilterPreset.last30Days => DateTimeRange(
        start: today.subtract(const Duration(days: 29)),
        end: today,
      ),
      DateFilterPreset.custom => () {
        final r = customRange;
        if (r == null) return DateTimeRange(start: today, end: today);
        final start = _dayOnly(r.start);
        final end = _dayOnly(r.end);
        return end.isBefore(start)
            ? DateTimeRange(start: end, end: start)
            : DateTimeRange(start: start, end: end);
      }(),
    };
  }

  bool matches(DateTime timestamp, {DateTime? now}) {
    final range = resolveRange(now: now);
    if (range == null) return true;
    final day = _dayOnly(timestamp);
    return !day.isBefore(range.start) && !day.isAfter(range.end);
  }

  String displayLabel({DateTime? now}) {
    if (preset != DateFilterPreset.custom) {
      return preset.label;
    }
    final range = resolveRange(now: now);
    if (range == null) return preset.label;
    return formatRangeShort(range);
  }

  static String formatRangeShort(DateTimeRange range) {
    String fmt(DateTime d) =>
        '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
    final s = _dayOnly(range.start);
    final e = _dayOnly(range.end);
    if (s == e) return fmt(s);
    String md(DateTime d) =>
        '${d.month.toString().padLeft(2, '0')}/${d.day.toString().padLeft(2, '0')}';
    if (s.year == e.year) {
      return '${md(s)} - ${md(e)}';
    }
    return '${fmt(s)} - ${fmt(e)}';
  }
}

class DateFilterBar extends StatelessWidget {
  const DateFilterBar({
    super.key,
    required this.value,
    required this.onChanged,
    this.allowAll = true,
    this.keyPrefix,
    this.english,
  });

  final DateFilterSelection value;
  final ValueChanged<DateFilterSelection> onChanged;
  final bool allowAll;
  final String? keyPrefix;
  final bool? english;

  bool get _isEnglish =>
      english ?? (appLanguageListenable.value == AppLanguage.en);

  String _presetLabel(DateFilterPreset preset) {
    if (!_isEnglish) return preset.label;
    return switch (preset) {
      DateFilterPreset.all => 'All',
      DateFilterPreset.today => 'Today',
      DateFilterPreset.yesterday => 'Yesterday',
      DateFilterPreset.last7Days => '7 days',
      DateFilterPreset.last30Days => '30 days',
      DateFilterPreset.custom => 'Pick dates',
    };
  }

  Key? _keyFor(String suffix) =>
      keyPrefix == null ? null : Key('${keyPrefix}_$suffix');

  Future<void> _pickCustomRange(BuildContext context) async {
    final now = DateTime.now();
    final currentRange =
        value.resolveRange(now: now) ??
        DateTimeRange(
          start: DateTime(now.year, now.month, now.day),
          end: DateTime(now.year, now.month, now.day),
        );
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2024),
      lastDate: DateTime(
        now.year,
        now.month,
        now.day,
      ).add(const Duration(days: 1)),
      initialDateRange: currentRange,
      helpText: _isEnglish ? 'Pick a date range' : 'ရက်အပိုင်းအခြား ရွေးချယ်ရန်',
      saveText: _isEnglish ? 'Select' : 'ရွေးမည်',
      cancelText: _isEnglish ? 'Cancel' : 'မလုပ်တော့ပါ',
    );
    if (picked != null) {
      onChanged(DateFilterSelection.custom(picked));
    }
  }

  @override
  Widget build(BuildContext context) {
    final presets = [
      if (allowAll)
        (
          preset: DateFilterPreset.all,
          selection: const DateFilterSelection.all(),
          suffix: 'all',
        ),
      (
        preset: DateFilterPreset.today,
        selection: const DateFilterSelection.today(),
        suffix: 'today',
      ),
      (
        preset: DateFilterPreset.yesterday,
        selection: const DateFilterSelection.yesterday(),
        suffix: 'yesterday',
      ),
      (
        preset: DateFilterPreset.last7Days,
        selection: const DateFilterSelection.last7Days(),
        suffix: '7d',
      ),
      (
        preset: DateFilterPreset.last30Days,
        selection: const DateFilterSelection.last30Days(),
        suffix: '30d',
      ),
    ];

    final isCustom = value.preset == DateFilterPreset.custom;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final item in presets) ...[
            ChoiceChip(
              key: _keyFor(item.suffix),
              label: Text(_presetLabel(item.preset)),
              selected: value.preset == item.preset,
              onSelected: (_) => onChanged(item.selection),
            ),
            const SizedBox(width: 6),
          ],
          ChoiceChip(
            key: _keyFor('custom'),
            avatar: Icon(
              Icons.date_range_outlined,
              size: 16,
              color: isCustom ? PosColors.primaryDark : PosColors.textSecondary,
            ),
            label: Text(
              isCustom
                  ? value.displayLabel()
                  : _presetLabel(DateFilterPreset.custom),
            ),
            selected: isCustom,
            onSelected: (_) => _pickCustomRange(context),
          ),
        ],
      ),
    );
  }
}
