import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../l10n/app_language.dart';
import '../l10n/ui.dart';

/// Switches the app between Burmese and English.
class LanguageToggleButton extends ConsumerWidget {
  const LanguageToggleButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final language = ref.watch(appLanguageProvider);
    final next = language == AppLanguage.my ? AppLanguage.en : AppLanguage.my;
    return TextButton.icon(
      key: const Key('language_toggle_button'),
      onPressed: () => ref.read(appLanguageProvider.notifier).setLanguage(next),
      icon: const Icon(Icons.translate_rounded, size: 16),
      label: Text(next.label),
      style: TextButton.styleFrom(
        visualDensity: VisualDensity.compact,
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        textStyle: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700),
      ),
    );
  }
}
