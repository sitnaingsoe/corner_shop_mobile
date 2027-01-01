import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_language.dart';
import '../l10n/ui.dart';
import '../theme/app_theme_mode.dart';

/// Switches the app between Light Mode and Dark Mode.
class ThemeModeToggleButton extends ConsumerWidget {
  const ThemeModeToggleButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(appThemeModeProvider);
    final isDark = mode == ThemeMode.dark;
    final isEnglish = ref.watch(appLanguageProvider) == AppLanguage.en;
    return IconButton(
      key: const Key('theme_mode_toggle_button'),
      visualDensity: VisualDensity.compact,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
      tooltip: isDark
          ? (isEnglish ? 'Switch to Light Mode' : 'Light Mode ပြောင်းမည်')
          : (isEnglish ? 'Switch to Dark Mode' : 'Dark Mode ပြောင်းမည်'),
      onPressed: () => ref.read(appThemeModeProvider.notifier).toggle(),
      icon: Icon(
        isDark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
        size: 20,
      ),
    );
  }
}
