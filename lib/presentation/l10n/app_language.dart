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

/// Returns [source] in [language]. Falls back to the Burmese source text.
String trFor(AppLanguage language, String source) {
  if (language == AppLanguage.my) return source;
  return enTranslations[source] ?? source;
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
