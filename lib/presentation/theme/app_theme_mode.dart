import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../l10n/ui.dart';

final appThemeModeProvider =
    NotifierProvider<AppThemeModeNotifier, ThemeMode>(
      AppThemeModeNotifier.new,
    );

/// Loads and saves the user's chosen light/dark theme mode.
class AppThemeModeNotifier extends Notifier<ThemeMode> {
  static const prefsKey = 'app_theme_mode';

  @override
  ThemeMode build() {
    Future.microtask(load);
    return ThemeMode.light;
  }

  Future<void> load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(prefsKey);
      if (raw == 'dark') {
        state = ThemeMode.dark;
      } else if (raw == 'system') {
        state = ThemeMode.system;
      } else if (raw == 'light') {
        state = ThemeMode.light;
      }
    } catch (_) {
      // Keep default light mode when preferences are unavailable.
    }
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = mode;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(prefsKey, mode.name);
    } catch (_) {
      // Choice still applies for the current session.
    }
  }

  Future<void> toggle() =>
      setThemeMode(state == ThemeMode.dark ? ThemeMode.light : ThemeMode.dark);
}
