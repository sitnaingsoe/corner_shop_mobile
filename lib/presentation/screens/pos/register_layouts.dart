part of '../pos_screen.dart';

class _ShiftClosedTopBanner extends StatelessWidget {
  const _ShiftClosedTopBanner({required this.onOpen});

  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    return Material(
      key: const Key('register_shift_closed_banner'),
      color: PosColors.warning.withValues(alpha: 0.16),
      child: InkWell(
        onTap: onOpen,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(
            children: [
              const Icon(
                Icons.info_outline,
                size: 18,
                color: PosColors.warning,
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'Shift မဖွင့်ရသေးပါ — ယခုဖွင့်ရန်',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: PosColors.textPrimary,
                  ),
                ),
              ),
              TextButton(
                key: const Key('register_open_shift_button'),
                onPressed: onOpen,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                ),
                child: const Text('ယခုဖွင့်ရန်'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TabletSplitRegisterLayout extends StatelessWidget {
  const _TabletSplitRegisterLayout({
    required this.searchController,
    required this.onScanPressed,
    required this.onTapProduct,
    required this.onShowMessage,
    required this.onChargePressed,
  });

  final TextEditingController searchController;
  final VoidCallback onScanPressed;
  final void Function(Product product) onTapProduct;
  final void Function(String message) onShowMessage;
  final VoidCallback onChargePressed;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        // Size the cart against the remaining content width (after the left
        // navigation rail) so both compact and expanded sidebar states fit cleanly.
        final cartWidth = (constraints.maxWidth * 0.36)
            .clamp(290.0, 380.0)
            .toDouble();
        return Row(
          children: [
            Expanded(
              child: Column(
                children: [
                  _CatalogToolbar(
                    searchController: searchController,
                    onScanPressed: onScanPressed,
                  ),
                  _PinnedFavoritesBar(onTapProduct: onTapProduct),
                  Expanded(
                    child: LayoutBuilder(
                      builder: (context, catalogConstraints) {
                        return _ProductGrid(
                          availableWidth: catalogConstraints.maxWidth,
                          onTapProduct: onTapProduct,
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
            SizedBox(
              key: const Key('tablet_cart_panel'),
              width: cartWidth,
              child: CartPanel(
                onShowMessage: onShowMessage,
                onChargePressed: onChargePressed,
              ),
            ),
          ],
        );
      },
    );
  }
}

class _PhoneRegisterLayout extends StatelessWidget {
  const _PhoneRegisterLayout({
    required this.searchController,
    required this.onScanPressed,
    required this.onTapProduct,
  });

  final TextEditingController searchController;
  final VoidCallback onScanPressed;
  final void Function(Product product) onTapProduct;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        _CatalogToolbar(
          searchController: searchController,
          onScanPressed: onScanPressed,
        ),
        _PinnedFavoritesBar(onTapProduct: onTapProduct),
        Expanded(
          child: LayoutBuilder(
            builder: (context, catalogConstraints) {
              return _ProductGrid(
                availableWidth: catalogConstraints.maxWidth,
                onTapProduct: onTapProduct,
              );
            },
          ),
        ),
      ],
    );
  }
}

class _CatalogToolbar extends ConsumerWidget {
  const _CatalogToolbar({
    required this.searchController,
    required this.onScanPressed,
  });

  final TextEditingController searchController;
  final VoidCallback onScanPressed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final catalogState = ref.watch(catalogNotifierProvider);
    final catalogNotifier = ref.read(catalogNotifierProvider.notifier);
    final language = ref.watch(appLanguageProvider);

    return Container(
      color: PosColors.cardOf(context),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const Key('product_search_field'),
                  controller: searchController,
                  onChanged: catalogNotifier.setSearchQuery,
                  decoration: InputDecoration(
                    hintText: trFor(
                      language,
                      'ပစ္စည်းအမည်၊ SKU သို့မဟုတ် ဘားကုဒ် ရှာဖွေပါ...',
                    ),
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: catalogState.searchQuery.isNotEmpty
                        ? IconButton(
                            onPressed: () {
                              searchController.clear();
                              catalogNotifier.setSearchQuery('');
                            },
                            icon: const Icon(Icons.clear),
                          )
                        : null,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              FilledButton.tonalIcon(
                key: const Key('barcode_scan_button'),
                onPressed: onScanPressed,
                icon: const Icon(Icons.qr_code_scanner),
                label: const Text('စကင်န်'),
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          SizedBox(
            height: 36,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.only(right: 16),
              children: [
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: const Text('အားလုံး'),
                    selected: catalogState.selectedCategoryId == null,
                    onSelected: (_) => catalogNotifier.setCategory(null),
                  ),
                ),
                ...catalogState.categories.map(
                  (category) => Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(category.name),
                      selected: catalogState.selectedCategoryId == category.id,
                      onSelected: (_) =>
                          catalogNotifier.setCategory(category.id),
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

class _PinnedFavoritesBar extends ConsumerWidget {
  const _PinnedFavoritesBar({required this.onTapProduct});

  final void Function(Product product) onTapProduct;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final favorites = ref.watch(
      catalogNotifierProvider.select((s) => s.favoriteProducts),
    );
    if (favorites.isEmpty) return const SizedBox.shrink();

    final priceTier = ref.watch(
      cartNotifierProvider.select((s) => s.priceTier),
    );
    final cartLines = ref.watch(cartNotifierProvider.select((s) => s.cart));
    final cartQtyByProductId = <String, double>{};
    for (final line in cartLines) {
      cartQtyByProductId[line.product.id] =
          (cartQtyByProductId[line.product.id] ?? 0) + line.baseQty;
    }
    final cartNotifier = ref.read(cartNotifierProvider.notifier);
    final catalogNotifier = ref.read(catalogNotifierProvider.notifier);
    final allowNegative = ref.watch(
      authNotifierProvider.select(
        (s) => s.session?.counter.allowNegativeStock ?? false,
      ),
    );
    final isEnglish = ref.watch(appLanguageProvider) == AppLanguage.en;

    return Container(
      key: const Key('pinned_favorites_bar'),
      width: double.infinity,
      decoration: BoxDecoration(
        color: PosColors.primarySoftOf(context),
        border: Border(
          top: BorderSide(color: PosColors.borderOf(context)),
          bottom: BorderSide(color: PosColors.borderOf(context)),
        ),
      ),
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
      child: Row(
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.star_rounded,
                size: 16,
                color: PosColors.warning,
              ),
              const SizedBox(width: 4),
              Text(
                isEnglish ? 'Quick' : 'အမြန်ရောင်း',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: PosColors.isDark(context)
                      ? PosColors.darkPrimary
                      : PosColors.primaryDark,
                ),
              ),
            ],
          ),
          const SizedBox(width: 10),
          Expanded(
            child: SizedBox(
              height: 36,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: favorites.length,
                separatorBuilder: (_, _) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final product = favorites[index];
                  final remaining = cartNotifier.remainingBaseStock(product);
                  final isOutOfStock =
                      product.trackInventory && !allowNegative && remaining <= 0;
                  final price = product.defaultUnit.priceFor(priceTier);
                  final inCartQty = cartQtyByProductId[product.id] ?? 0;
                  final inCart = inCartQty > 0;

                  return Tooltip(
                    message: isEnglish
                        ? 'Tap to add • Long press to unpin'
                        : 'နှိပ်၍ ဈေးခြင်းထည့်ပါ • ဖိထား၍ ဖြုတ်ပါ',
                    child: Material(
                      color: inCart
                          ? PosColors.primary
                          : isOutOfStock
                          ? PosColors.surfaceMutedOf(context)
                          : PosColors.cardOf(context),
                      borderRadius: BorderRadius.circular(10),
                      child: InkWell(
                        key: Key('favorite_quick_tap_${product.sku}'),
                        borderRadius: BorderRadius.circular(10),
                        onTap: isOutOfStock ? null : () => onTapProduct(product),
                        onLongPress: () =>
                            catalogNotifier.toggleFavoriteProduct(product.id),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: inCart
                                  ? PosColors.primary
                                  : PosColors.borderStrongOf(context),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              ConstrainedBox(
                                constraints: const BoxConstraints(maxWidth: 130),
                                child: Text(
                                  product.name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: inCart
                                        ? Colors.white
                                        : isOutOfStock
                                        ? PosColors.textMuted
                                        : PosColors.textPrimaryOf(context),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                isOutOfStock
                                    ? (isEnglish ? 'Out' : 'ကုန်')
                                    : formatMmk(price),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: inCart
                                      ? Colors.white.withValues(alpha: 0.92)
                                      : isOutOfStock
                                      ? PosColors.danger
                                      : PosColors.isDark(context)
                                      ? PosColors.darkPrimary
                                      : PosColors.primaryDark,
                                ),
                              ),
                              if (inCart) ...[
                                const SizedBox(width: 5),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 5,
                                    vertical: 1,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.22),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    formatQty(inCartQty),
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      color: Colors.white,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ProductGrid extends ConsumerWidget {
  const _ProductGrid({
    required this.availableWidth,
    required this.onTapProduct,
  });

  final double availableWidth;
  final void Function(Product product) onTapProduct;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groups = ref.watch(
      catalogNotifierProvider.select((s) => s.groupedFilteredProducts),
    );
    final favoriteIds = ref.watch(
      catalogNotifierProvider.select((s) => s.favoriteProductIds),
    );
    final catalogNotifier = ref.read(catalogNotifierProvider.notifier);
    final isEnglish = ref.watch(appLanguageProvider) == AppLanguage.en;
    final priceTier = ref.watch(
      cartNotifierProvider.select((s) => s.priceTier),
    );
    final cartLines = ref.watch(cartNotifierProvider.select((s) => s.cart));
    final cartQtyByProductId = <String, double>{};
    for (final line in cartLines) {
      cartQtyByProductId[line.product.id] =
          (cartQtyByProductId[line.product.id] ?? 0) + line.baseQty;
    }
    final cartNotifier = ref.read(cartNotifierProvider.notifier);
    final allowNegative = ref.watch(
      authNotifierProvider.select(
        (s) => s.session?.counter.allowNegativeStock ?? false,
      ),
    );

    if (groups.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.search_off_rounded,
                size: 48,
                color: Color(0xFF94A3B8),
              ),
              SizedBox(height: 10),
              Text(
                'ကိုက်ညီသော ပစ္စည်းမတွေ့ပါ။',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: PosColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    final crossAxisCount = availableWidth >= 900
        ? 4
        : availableWidth >= 600
        ? 3
        : 2;

    return GridView.builder(
      padding: const EdgeInsets.all(14),
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: crossAxisCount,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: availableWidth < 400 ? 0.78 : 0.85,
      ),
      itemCount: groups.length,
      itemBuilder: (context, index) {
        final group = groups[index];
        final product = group.primary;
        final isMulti = group.isMultiVariant;
        final remaining = isMulti
            ? group.variants.fold<double>(
                0,
                (sum, v) => sum + cartNotifier.remainingBaseStock(v),
              )
            : cartNotifier.remainingBaseStock(product);
        final isOutOfStock = isMulti
            ? group.variants.every(
                (v) =>
                    v.trackInventory &&
                    !allowNegative &&
                    cartNotifier.remainingBaseStock(v) <= 0,
              )
            : (product.trackInventory && !allowNegative && remaining <= 0);
        final isLowStock =
            product.trackInventory &&
            remaining > 0 &&
            remaining <= product.lowStockThreshold;

        final prices =
            group.variants
                .map((v) => v.defaultUnit.priceFor(priceTier))
                .toList()
              ..sort();
        final minPrice = prices.first;
        final maxPrice = prices.last;
        final priceText = minPrice == maxPrice
            ? formatMmk(minPrice)
            : '${formatMmk(minPrice)}+';
        final visual = visualForProductKey(product.visualKey);
        final inCartQty = isMulti
            ? group.variants.fold<double>(
                0,
                (sum, v) => sum + (cartQtyByProductId[v.id] ?? 0),
              )
            : (cartQtyByProductId[product.id] ?? 0);
        final inCart = inCartQty > 0;

        return InkWell(
          key: isMulti
              ? Key('product_group_card_${group.groupKey}')
              : Key('product_card_${product.sku}'),
          onTap: isOutOfStock
              ? null
              : () async {
                  if (!isMulti) {
                    onTapProduct(product);
                    return;
                  }
                  final selected = await showVariantPickerDialog(
                    context,
                    group: group,
                    priceTier: priceTier,
                    allowNegativeStock: allowNegative,
                  );
                  if (selected != null) {
                    onTapProduct(selected);
                  }
                },
          borderRadius: BorderRadius.circular(16),
          child: Opacity(
            opacity: isOutOfStock ? 0.55 : 1,
            child: Material(
              color: Colors.transparent,
              child: Ink(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: inCart
                      ? PosColors.primaryLightOf(context).withValues(alpha: 0.45)
                      : PosColors.cardOf(context),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: inCart
                        ? PosColors.primary
                        : isMulti
                        ? PosColors.primary.withValues(alpha: 0.35)
                        : PosColors.borderOf(context),
                    width: inCart ? 1.6 : 1,
                  ),
                  boxShadow: PosColors.isDark(context) ? null : PosShadows.card,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: product.photoBase64 != null
                                ? ProductPhoto(
                                    key: Key('product_photo_${product.sku}'),
                                    photoBase64: product.photoBase64,
                                    size: null,
                                    radius: 12,
                                  )
                                : Container(
                                    decoration: BoxDecoration(
                                      color: visual.$1.withValues(alpha: 0.12),
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                    child: Icon(
                                      visual.$2,
                                      color: visual.$1,
                                      size: 34,
                                    ),
                                  ),
                          ),
                          Positioned(
                            top: 6,
                            left: 6,
                            child: Material(
                              color: PosColors.cardOf(
                                context,
                              ).withValues(alpha: 0.9),
                              shape: const CircleBorder(),
                              child: InkWell(
                                key: Key('pin_favorite_${product.sku}'),
                                customBorder: const CircleBorder(),
                                onTap: () => catalogNotifier
                                    .toggleFavoriteProduct(product.id),
                                child: Tooltip(
                                  message: favoriteIds.contains(product.id)
                                      ? (isEnglish
                                            ? 'Remove from Quick-Sell'
                                            : 'အမြန်ရောင်းမှ ဖြုတ်မည်')
                                      : (isEnglish
                                            ? 'Pin to Quick-Sell'
                                            : 'အမြန်ရောင်းတွင် တွဲထားမည်'),
                                  child: Padding(
                                    padding: const EdgeInsets.all(5),
                                    child: Icon(
                                      favoriteIds.contains(product.id)
                                          ? Icons.star_rounded
                                          : Icons.star_border_rounded,
                                      size: 16,
                                      color: favoriteIds.contains(product.id)
                                          ? PosColors.warning
                                          : PosColors.textMuted,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            top: 6,
                            right: 6,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: isOutOfStock
                                    ? PosColors.danger.withValues(alpha: 0.9)
                                    : isLowStock
                                    ? PosColors.warning.withValues(alpha: 0.92)
                                    : PosColors.cardOf(
                                        context,
                                      ).withValues(alpha: 0.92),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                isOutOfStock
                                    ? 'ကုန်ပြီ'
                                    : '${remaining.toInt()} ${product.baseUnitName}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: isOutOfStock || isLowStock
                                      ? Colors.white
                                      : PosColors.textSecondary,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      group.displayName,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: PosColors.textPrimaryOf(context),
                      ),
                    ),
                    Text(
                      isMulti
                          ? '${group.variants.length} Variants'
                          : product.sku,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: isMulti ? FontWeight.w600 : FontWeight.w400,
                        color: isMulti
                            ? PosColors.primary
                            : const Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Text(
                            priceText,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: PosColors.primary,
                            ),
                          ),
                        ),
                        if (inCart)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: PosColors.primary,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.check_rounded,
                                  size: 11,
                                  color: Colors.white,
                                ),
                                const SizedBox(width: 2),
                                Text(
                                  '${formatQty(inCartQty)} ${product.baseUnitName}',
                                  style: const TextStyle(
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                  ),
                                ),
                              ],
                            ),
                          )
                        else if (isMulti)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: PosColors.primaryLight,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: const Text(
                              'ရွေးရန်',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: PosColors.primary,
                              ),
                            ),
                          )
                        else if (product.units.length > 1)
                          Text(
                            '${product.units.length} ယူနစ်',
                            style: const TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: PosColors.textSecondary,
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _MobileCartBar extends ConsumerWidget {
  const _MobileCartBar({
    super.key,
    required this.onTapCart,
  });

  final VoidCallback onTapCart;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final totals = ref.watch(cartTotalsProvider);
    final heldCount = ref.watch(
      cartNotifierProvider.select((s) => s.heldBills.length),
    );
    final isEnglish = ref.watch(appLanguageProvider) == AppLanguage.en;
    final count = totals.totalUnitCount;
    final hasItems = count > 0;

    final summaryText = hasItems
        ? (isEnglish
              ? '$count ${count == 1 ? 'item' : 'items'}${heldCount > 0 ? ' • Held $heldCount' : ''}'
              : '$count ခု${heldCount > 0 ? ' • ဆိုင်း $heldCount' : ''}')
        : (heldCount > 0
              ? (isEnglish
                    ? 'Held bills ($heldCount)'
                    : 'ဆိုင်းထားသော ဘောင်ချာ ($heldCount)')
              : 'ဈေးခြင်းတောင်း လွတ်နေသည်');

    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      decoration: BoxDecoration(
        color: PosColors.cardOf(context),
        border: Border(top: BorderSide(color: PosColors.borderOf(context))),
        boxShadow: PosColors.isDark(context)
            ? null
            : const [
                BoxShadow(
                  color: Color(0x140F172A),
                  blurRadius: 16,
                  offset: Offset(0, -4),
                ),
              ],
      ),
      child: SafeArea(
        top: false,
        child: Row(
          children: [
            Expanded(
              child: FilledButton(
                key: const Key('mobile_view_cart_button'),
                onPressed: onTapCart,
                style: FilledButton.styleFrom(
                  backgroundColor: hasItems
                      ? PosColors.primaryDark
                      : const Color(0xFF334155),
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 30,
                      height: 30,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(9),
                      ),
                      child: const Icon(Icons.shopping_cart_outlined, size: 18),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: hasItems
                          ? Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  summaryText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w500,
                                    color: Colors.white.withValues(alpha: 0.88),
                                    height: 1.2,
                                  ),
                                ),
                                Text(
                                  formatMmk(totals.grandTotal),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    height: 1.25,
                                  ),
                                ),
                              ],
                            )
                          : Text(
                              summaryText,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.keyboard_arrow_up, size: 18),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
