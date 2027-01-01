import 'package:corner_shop_mobile/presentation/l10n/ui.dart';
import 'package:corner_shop_mobile/presentation/providers/auth_provider.dart';
import 'package:corner_shop_mobile/presentation/providers/cart_provider.dart';
import 'package:corner_shop_mobile/presentation/providers/catalog_provider.dart';
import 'package:corner_shop_mobile/presentation/providers/di_providers.dart';
import 'package:corner_shop_mobile/presentation/providers/shift_provider.dart';
import 'package:corner_shop_mobile/presentation/screens/pos_screen.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'support/test_support.dart';

void main() {
  testWidgets(
    'Pinning favorite products shows Quick-Tap bar and adds to cart in one tap',
    (tester) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final overrides = [...testOverrides()];
      late ProviderContainer container;

      await tester.pumpWidget(
        ProviderScope(
          overrides: overrides,
          child: MaterialApp(
            home: Consumer(
              builder: (context, ref, _) {
                container = ProviderScope.containerOf(context);
                final authed = ref.watch(
                  authNotifierProvider.select((s) => s.isAuthenticated),
                );
                return authed ? const PosScreen() : const SizedBox.shrink();
              },
            ),
          ),
        ),
      );

      expect(
        await container
            .read(authNotifierProvider.notifier)
            .login(email: 'owner@cornershop.local', password: 'Owner@12345'),
        isTrue,
      );
      await container
          .read(shiftNotifierProvider.notifier)
          .openShift(openingCash: 50000);
      await tester.pumpAndSettle();

      // Initially no favorites pinned, so Quick-Tap bar is hidden
      expect(find.byKey(const Key('pinned_favorites_bar')), findsNothing);

      final firstProduct = container
          .read(catalogNotifierProvider)
          .groupedFilteredProducts
          .first
          .primary;

      // Tap the star button on the first product card to pin it
      await tester.tap(find.byKey(Key('pin_favorite_${firstProduct.sku}')));
      await tester.pumpAndSettle();

      // Quick-Tap bar appears with the pinned product
      expect(find.byKey(const Key('pinned_favorites_bar')), findsOneWidget);
      expect(
        find.byKey(Key('favorite_quick_tap_${firstProduct.sku}')),
        findsOneWidget,
      );

      // Verify persistence in SessionPreferences
      final session = container.read(authNotifierProvider).session!;
      final savedIds = await container
          .read(sessionPreferencesProvider)
          .loadFavoriteProductIds(session.shop.id);
      expect(savedIds, contains(firstProduct.id));

      // Tapping the quick-tap chip adds it directly to the cart
      expect(container.read(cartNotifierProvider).cart, isEmpty);
      await tester.tap(
        find.byKey(Key('favorite_quick_tap_${firstProduct.sku}')),
      );
      await tester.pumpAndSettle();

      final cart = container.read(cartNotifierProvider).cart;
      expect(cart.length, 1);
      expect(cart.first.product.id, firstProduct.id);
      expect(cart.first.qty, 1);

      // Long-pressing the quick-tap chip unpins it and hides the bar
      await tester.longPress(
        find.byKey(Key('favorite_quick_tap_${firstProduct.sku}')),
      );
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('pinned_favorites_bar')), findsNothing);
    },
  );
}
