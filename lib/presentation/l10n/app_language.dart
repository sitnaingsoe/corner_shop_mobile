import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'en_translations.dart';

/// Languages the app can show.
enum AppLanguage {
  my('my', 'မြန်မာ'),
  en('en', 'English');

  const AppLanguage(this.code, this.label);

  final String code;
  final String label;
}

/// Current language for code that has no build context (widgets, formatters).
///
/// The root widget listens to this notifier and rebuilds the app when it
/// changes, so every [Text] picks the new language.
final ValueNotifier<AppLanguage> appLanguageListenable = ValueNotifier(
  AppLanguage.my,
);

/// Returns [source] in the active language. Falls back to Burmese.
String tr(String source) => trFor(appLanguageListenable.value, source);

final RegExp _myanmarCharRegex = RegExp(r'[\u1000-\u109F]');

/// Ordered phrase replacements used as a fallback when an interpolated
/// Burmese string is not an exact key in [enTranslations].
const List<(String, String)> _dynamicEnReplacements = [
  // Multi-word prefixes & labels (longest first)
  ('ခဏဆိုင်းထားသော ဘောင်ချာများ', 'Held Bills'),
  ('ဆိုင်းပိတ် စာရင်းချုပ် မှတ်တမ်း', 'Closed Shift Z-Reports'),
  ('အသေးသုံး / ငွေသွင်းထုတ် မှတ်တမ်း', 'Cash In/Out Log'),
  ('စုစုပေါင်း ပေးရန်ကျန် (AP):', 'Total Payable (AP):'),
  ('စုစုပေါင်း ရရန်ရှိငွေ:', 'Total Receivable:'),
  ('ပေးရန်ကျန်ငွေ (AP):', 'Payable (AP):'),
  ('ပေးရန်ကျန် (AP):', 'Payable (AP):'),
  ('လက်ရှိအကြွေးကျန်:', 'Current Debt:'),
  ('လက်ရှိအကြွေး:', 'Current Debt:'),
  ('အကြွေးကျန်:', 'Debt Due:'),
  ('အသားတင်အမြတ် (Profit', 'Net Profit ('),
  ('အရောင်းအစီရင်ခံစာ', 'Sales Report'),
  ('လုပ်ဆောင်ချက် မှတ်တမ်း', 'Audit Trail'),
  ('လုပ်ဆောင်ချက်', 'Audit'),
  ('လုပ်ဆောင်သူ:', 'Actor:'),
  ('ခွင့်ပြုသူ:', 'Approved by:'),
  ('ဆိုင်းပိတ်မှတ်ချက်:', 'Closing note:'),
  ('Print Preview ကြည့်မည်', 'Print Preview'),
  ('Print ထုတ်မည်', 'Print'),
  ('MMQR / KBZPay QR ပြမည်', 'Show MMQR / KBZPay QR'),
  ('တစ်စိတ်တစ်ပိုင်းပေး + ကျန်', 'Partial pay + remaining'),
  ('အကြွေးမှတ်', 'on credit'),
  ('လက်ရှိအရောင်း', 'Current Sale'),
  ('ငွေရှင်းမည်', 'Checkout'),
  ('ဆိုင်းဘောင်ချာ', 'Held Bill'),
  ('Sync စောင့်ဆိုင်း', 'Pending Sync'),
  ('Sync ပြီး:', 'Synced:'),
  ('Sync ပြီး', 'Synced'),
  ('စောင့်ဆိုင်း:', 'Pending:'),
  ('သတိပြုရန်:', 'Attention:'),
  ('သတိပြုရန်', 'Attention'),
  ('Stock အားလုံး', 'All Stock'),
  ('လက်ကျန်နည်း', 'Low Stock'),
  ('အဝင်/အထွက်', 'Movements'),
  ('Archive လုပ်ထားသည်', 'Archived'),
  ('Stock လှုပ်ရှားမှု', 'Stock Movements'),
  ('ပြင်ဆင်မှု မှတ်တမ်း', 'Edit History'),
  ('ဖောက်သည်စာရင်း', 'Customers'),
  ('အကြွေးမှတ်တမ်း', 'Credit Ledger'),
  ('ဖောက်သည်:', 'Customer:'),
  ('အော်ဒါတန်ဖိုး:', 'Order total:'),
  ('လက်ခံရန်ကျန်', 'Pending Receive'),
  ('လက်ခံ:', 'Received:'),
  ('ပေးပြီး:', 'Paid:'),
  ('အားလုံး', 'All'),
  ('အခွန်', 'Tax'),
  ('လျှော့ဈေး', 'Discount'),
  ('အများဆုံး:', 'Max:'),
  ('မူရင်း:', 'Original:'),
  ('အမှတ်စဉ်:', 'Ref:'),
  ('ပြီးစီးအရောင်း', 'Completed Sales'),
  ('(+) ငွေသားအရောင်း', '(+) Cash Sales'),
  ('ဖွင့်သူ:', 'Opened by:'),
  ('ပိတ်သူ:', 'Closed by:'),
  ('ဖွင့်:', 'Opened:'),
  ('ပြန်ပိတ်', 'Lock'),
  ('ဖိုင်တည်နေရာ:', 'File location:'),
  ('ပြေစာ', 'Receipt'),
  ('ကျသင့်ငွေ', 'Total'),
  ('အရင်း:', 'Cost:'),
  ('အမြတ်', 'Profit'),
  ('ရောင်းရ', 'sold'),
  ('သတိပေး <=', 'Alert <='),
  ('Low-stock သတိပေး:', 'Low-stock alert:'),
  ('အရောင်:', 'Color:'),
  ('ဆိုဒ်:', 'Size:'),
  ('အရသာ:', 'Flavor:'),
  ('လက်လီယူနစ်', 'base units'),
  ('ပြီးနောက်:', 'After:'),
  ('ဆိုင်း', 'Held'),
  ('ကျန်', 'Due'),
  // Common trailing units/counters
  (' ကျပ်', ' MMK'),
  (' မျိုး', ' items'),
  (' ကြိမ်', ' sales'),
  (' ဦး', ' customers'),
];

/// Returns [source] in [language]. Falls back to the Burmese source text.
String trFor(AppLanguage language, String source) {
  if (language == AppLanguage.my) return source;
  final exact = enTranslations[source];
  if (exact != null) return exact;
  if (!_myanmarCharRegex.hasMatch(source)) return source;

  var translated = source;
  for (final (mm, en) in _dynamicEnReplacements) {
    if (translated.contains(mm)) {
      translated = translated.replaceAll(mm, en);
    }
  }
  return translated;
}

final appLanguageProvider =
    NotifierProvider<AppLanguageNotifier, AppLanguage>(
      AppLanguageNotifier.new,
    );

/// Loads and saves the chosen app language.
class AppLanguageNotifier extends Notifier<AppLanguage> {
  static const prefsKey = 'app_language';

  @override
  AppLanguage build() {
    appLanguageListenable.value = AppLanguage.my;
    Future.microtask(load);
    return AppLanguage.my;
  }

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final code = prefs.getString(prefsKey);
      final language = AppLanguage.values.firstWhere(
        (l) => l.code == code,
        orElse: () => AppLanguage.my,
      );
      appLanguageListenable.value = language;
      state = language;
    } catch (_) {
      // Keep the default language when preferences are not available.
    }
  }

  Future<void> setLanguage(AppLanguage language) async {
    appLanguageListenable.value = language;
    state = language;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(prefsKey, language.code);
    } catch (_) {
      // The choice still applies for this session.
    }
  }

  Future<void> toggle() => setLanguage(
    state == AppLanguage.my ? AppLanguage.en : AppLanguage.my,
  );
}
