import 'package:corner_shop_mobile/presentation/l10n/ui.dart';
import 'package:corner_shop_mobile/presentation/theme/app_theme_mode.dart';
import 'package:corner_shop_mobile/presentation/theme/pos_theme.dart';
import 'package:corner_shop_mobile/presentation/widgets/theme_mode_toggle.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'ThemeModeToggleButton switches between Light and Dark themes and persists',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      late Brightness currentBrightness;

      await tester.pumpWidget(
        ProviderScope(
          child: Consumer(
            builder: (context, ref, _) {
              final themeMode = ref.watch(appThemeModeProvider);
              return MaterialApp(
                theme: buildPosTheme(),
                darkTheme: buildPosDarkTheme(),
                themeMode: themeMode,
                home: Builder(
                  builder: (ctx) {
                    currentBrightness = Theme.of(ctx).brightness;
                    return const Scaffold(
                      body: Center(child: ThemeModeToggleButton()),
                    );
                  },
                ),
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Starts in Light Mode
      expect(currentBrightness, Brightness.light);

      // Tap toggle -> switches to Dark Mode
      await tester.tap(find.byKey(const Key('theme_mode_toggle_button')));
      await tester.pumpAndSettle();
      expect(currentBrightness, Brightness.dark);

      // Persisted to SharedPreferences
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(AppThemeModeNotifier.prefsKey), 'dark');

      // Tap toggle again -> switches back to Light Mode
      await tester.tap(find.byKey(const Key('theme_mode_toggle_button')));
      await tester.pumpAndSettle();
      expect(currentBrightness, Brightness.light);
      expect(prefs.getString(AppThemeModeNotifier.prefsKey), 'light');
    },
  );

  testWidgets(
    'Dark mode automatically remaps light-palette Text and Container colors for readability',
    (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          theme: buildPosTheme(),
          darkTheme: buildPosDarkTheme(),
          themeMode: ThemeMode.dark,
          home: Scaffold(
            body: Container(
              key: const Key('adapted_box'),
              color: Colors.white,
              child: const Text(
                'Sample Label',
                style: TextStyle(color: PosColors.textPrimary),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final boxFinder = find.descendant(
        of: find.byKey(const Key('adapted_box')),
        matching: find.byType(ColoredBox),
      );
      final coloredBox = tester.widget<ColoredBox>(boxFinder.first);
      expect(coloredBox.color, PosColors.darkCard);

      final richText = tester.widget<RichText>(find.byType(RichText).first);
      expect(richText.text.style?.color, PosColors.darkTextPrimary);
    },
  );
}
