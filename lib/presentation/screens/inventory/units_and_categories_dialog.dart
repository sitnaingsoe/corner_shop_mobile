part of '../inventory_screen.dart';

enum ManageCatalogTab { units, categories }

Future<void> showUnitsAndCategoriesDialog(
  BuildContext context, {
  ManageCatalogTab initialTab = ManageCatalogTab.units,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => _UnitsAndCategoriesDialog(initialTab: initialTab),
  );
}

class _UnitsAndCategoriesDialog extends ConsumerStatefulWidget {
  const _UnitsAndCategoriesDialog({
    this.initialTab = ManageCatalogTab.units,
  });

  final ManageCatalogTab initialTab;

  @override
  ConsumerState<_UnitsAndCategoriesDialog> createState() =>
      _UnitsAndCategoriesDialogState();
}

class _UnitsAndCategoriesDialogState
    extends ConsumerState<_UnitsAndCategoriesDialog>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 2,
      vsync: this,
      initialIndex: widget.initialTab == ManageCatalogTab.units ? 0 : 1,
    );
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  IconData _shopTypeIcon(StoreBusinessType type) {
    switch (type) {
      case StoreBusinessType.general:
        return Icons.storefront_rounded;
      case StoreBusinessType.electrical:
        return Icons.electrical_services_rounded;
      case StoreBusinessType.cabinet:
        return Icons.chair_outlined;
    }
  }

  Future<void> _addUnit(StoreBusinessType businessType, bool english) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _NameInputDialog(
        title: english ? 'Add New Unit' : 'ယူနစ်အသစ် ဖန်တီးရန်',
        label: businessType.baseUnitHint(english: english),
        fieldKey: const Key('manage_new_unit_field'),
        confirmKey: const Key('manage_confirm_new_unit_button'),
      ),
    );
    if (name == null || !mounted) return;
    final res = await ref
        .read(catalogNotifierProvider.notifier)
        .createUnit(businessType: businessType, name: name);
    if (!mounted) return;
    if (res.error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(res.error!)));
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          english
              ? 'Added unit "${res.unitName}"'
              : '"${res.unitName}" ယူနစ် ထည့်သွင်းပြီးပါပြီ။',
        ),
      ),
    );
  }

  Future<void> _deleteUnit({
    required StoreBusinessType businessType,
    required String unitName,
    required int usedCount,
    required bool english,
  }) async {
    if (usedCount > 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            english
                ? 'Cannot delete "$unitName" because $usedCount product(s) use it.'
                : '"$unitName" ယူနစ်ကို ပစ္စည်း $usedCount ခုတွင် အသုံးပြုနေသောကြောင့် ဖျက်၍မရပါ။',
          ),
        ),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(english ? 'Delete Unit?' : 'ယူနစ် ဖျက်မလား?'),
        content: Text(
          english
              ? 'Delete unit "$unitName" from ${businessType.englishLabel}?'
              : '${businessType.label} မှ "$unitName" ယူနစ်ကို ဖျက်မည်လား?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(english ? 'Cancel' : 'မလုပ်တော့ပါ'),
          ),
          FilledButton(
            key: const Key('confirm_delete_unit_button'),
            style: FilledButton.styleFrom(backgroundColor: PosColors.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(english ? 'Delete' : 'ဖျက်မည်'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final error = await ref
        .read(catalogNotifierProvider.notifier)
        .deleteUnit(businessType: businessType, name: unitName);
    if (!mounted) return;
    if (error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          english
              ? 'Deleted unit "$unitName"'
              : '"$unitName" ယူနစ်ကို ဖျက်ပြီးပါပြီ။',
        ),
      ),
    );
  }

  Future<void> _restoreDefaults(
    StoreBusinessType businessType,
    bool english,
  ) async {
    final error = await ref
        .read(catalogNotifierProvider.notifier)
        .restoreDefaultUnits(businessType);
    if (!mounted) return;
    if (error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          english
              ? 'Restored default units for ${businessType.englishLabel}'
              : '${businessType.label} အတွက် မူလယူနစ်များ ပြန်ထည့်ပြီးပါပြီ။',
        ),
      ),
    );
  }

  Future<void> _addCategory(bool english) async {
    final name = await showDialog<String>(
      context: context,
      builder: (_) => _NameInputDialog(
        title: english ? 'Add New Category' : 'အမျိုးအစားအသစ် ဖန်တီးရန်',
        label: english
            ? 'Category name (e.g. Drinks, Cables, Cabinets)'
            : 'အမျိုးအစားအမည် (ဥပမာ - အချိုရည်၊ မုန့်)',
        fieldKey: const Key('manage_new_category_field'),
        confirmKey: const Key('manage_confirm_new_category_button'),
      ),
    );
    if (name == null || !mounted) return;
    final res = await ref
        .read(catalogNotifierProvider.notifier)
        .createCategory(name);
    if (!mounted) return;
    if (res.error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(res.error!)));
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          english
              ? 'Added category "${res.category!.name}"'
              : '"${res.category!.name}" အမျိုးအစား ထည့်သွင်းပြီးပါပြီ။',
        ),
      ),
    );
  }

  Future<void> _deleteCategory({
    required Category category,
    required int productCount,
    required bool english,
  }) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(english ? 'Delete Category?' : 'အမျိုးအစား ဖျက်မလား?'),
        content: Text(
          productCount > 0
              ? (english
                  ? 'Delete "${category.name}"? $productCount product(s) in this category will become uncategorized.'
                  : '"${category.name}" အမျိုးအစားကို ဖျက်မည်လား? ဤအမျိုးအစားအောက်ရှိ ပစ္စည်း $productCount ခုသည် အမျိုးအစားမရှိ (None) ဖြစ်သွားပါမည်။')
              : (english
                  ? 'Delete category "${category.name}"?'
                  : '"${category.name}" အမျိုးအစားကို ဖျက်မည်လား?'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(english ? 'Cancel' : 'မလုပ်တော့ပါ'),
          ),
          FilledButton(
            key: const Key('confirm_delete_category_button'),
            style: FilledButton.styleFrom(backgroundColor: PosColors.danger),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(english ? 'Delete' : 'ဖျက်မည်'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final error = await ref
        .read(catalogNotifierProvider.notifier)
        .deleteCategory(category.id);
    if (!mounted) return;
    if (error != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(error)));
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          english
              ? 'Deleted category "${category.name}"'
              : '"${category.name}" အမျိုးအစားကို ဖျက်ပြီးပါပြီ။',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final english = ref.watch(appLanguageProvider) == AppLanguage.en;
    final businessType = ref.watch(shopBusinessConfigProvider).businessType;
    final catalog = ref.watch(catalogNotifierProvider);
    final canManage = ref.watch(
      authNotifierProvider.select(
        (s) => s.session?.role.canManageCatalogAndStock ?? false,
      ),
    );

    final units = catalog.unitsFor(businessType);
    final categories = catalog.categories;

    final unitUsageCounts = <String, int>{};
    final categoryUsageCounts = <String, int>{};
    for (final product in catalog.products) {
      final uKey = product.baseUnitName.trim().toLowerCase();
      if (uKey.isNotEmpty) {
        unitUsageCounts[uKey] = (unitUsageCounts[uKey] ?? 0) + 1;
      }
      final catId = product.categoryId;
      if (catId != null && catId.isNotEmpty) {
        categoryUsageCounts[catId] = (categoryUsageCounts[catId] ?? 0) + 1;
      }
    }

    final hasDeletedPresets = businessType.unitPresets.any(
      (preset) => !units.any(
        (u) => u.trim().toLowerCase() == preset.trim().toLowerCase(),
      ),
    );

    return Dialog(
      key: const Key('units_and_categories_dialog'),
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      backgroundColor: PosColors.surfaceOf(context),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 640),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: PosColors.primaryLightOf(context),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.category_outlined,
                      size: 20,
                      color: PosColors.primary,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          english
                              ? 'Units & Categories'
                              : 'ယူနစ်နှင့် အမျိုးအစားများ',
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: PosColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Row(
                          children: [
                            Icon(
                              _shopTypeIcon(businessType),
                              size: 13,
                              color: PosColors.primary,
                            ),
                            const SizedBox(width: 4),
                            Expanded(
                              child: Text(
                                english
                                    ? businessType.englishLabel
                                    : businessType.label,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: PosColors.primary,
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Container(
              margin: const EdgeInsets.symmetric(horizontal: 16),
              decoration: BoxDecoration(
                color: PosColors.surfaceMutedOf(context),
                borderRadius: BorderRadius.circular(12),
              ),
              child: TabBar(
                controller: _tabController,
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                indicator: BoxDecoration(
                  color: PosColors.primary,
                  borderRadius: BorderRadius.circular(10),
                ),
                labelColor: Colors.white,
                unselectedLabelColor: PosColors.textSecondary,
                labelStyle: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 13,
                ),
                padding: const EdgeInsets.all(4),
                tabs: [
                  Tab(
                    key: const Key('manage_tab_units'),
                    text: english
                        ? 'Units (${units.length})'
                        : 'ယူနစ်များ (${units.length})',
                  ),
                  Tab(
                    key: const Key('manage_tab_categories'),
                    text: english
                        ? 'Categories (${categories.length})'
                        : 'အမျိုးအစားများ (${categories.length})',
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  // Tab 1: Units
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                english
                                    ? 'Units for ${businessType.englishLabel}'
                                    : '${businessType.label} အတွက် ယူနစ်များ',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: PosColors.textSecondary,
                                ),
                              ),
                            ),
                            if (canManage && hasDeletedPresets)
                              TextButton.icon(
                                key: const Key('restore_default_units_button'),
                                onPressed: () =>
                                    _restoreDefaults(businessType, english),
                                icon: const Icon(Icons.restore_rounded, size: 16),
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                ),
                                label: Text(
                                  english ? 'Restore' : 'မူလ',
                                  style: const TextStyle(fontSize: 12),
                                ),
                              ),
                            if (canManage) ...[
                              const SizedBox(width: 4),
                              FilledButton.icon(
                                key: const Key('manage_add_unit_button'),
                                onPressed: () =>
                                    _addUnit(businessType, english),
                                icon: const Icon(Icons.add_rounded, size: 17),
                                label: Text(
                                  english ? 'Add Unit' : 'ယူနစ်အသစ်',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                style: FilledButton.styleFrom(
                                  backgroundColor: PosColors.primary,
                                  foregroundColor: Colors.white,
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 9,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: units.isEmpty
                            ? Center(
                                child: Text(
                                  english ? 'No units yet.' : 'ယူနစ် မရှိသေးပါ။',
                                  style: const TextStyle(
                                    color: PosColors.textSecondary,
                                  ),
                                ),
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                                itemCount: units.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 8),
                                itemBuilder: (_, index) {
                                  final unit = units[index];
                                  final displayLabel = businessType
                                      .unitDisplayLabel(unit, english: english);
                                  final hasExtraLabel =
                                      displayLabel.trim() != unit.trim();
                                  final isPreset = businessType.unitPresets.any(
                                    (p) =>
                                        p.trim().toLowerCase() ==
                                        unit.trim().toLowerCase(),
                                  );
                                  final usedCount =
                                      unitUsageCounts[unit.trim().toLowerCase()] ??
                                          0;

                                  return Container(
                                    key: Key('unit_item_$unit'),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 10,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(12),
                                      border:
                                          Border.all(color: PosColors.border),
                                    ),
                                    child: Row(
                                      children: [
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Row(
                                                children: [
                                                  Flexible(
                                                    child: Text(
                                                      unit,
                                                      style: const TextStyle(
                                                        fontSize: 14,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: PosColors
                                                            .textPrimary,
                                                      ),
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                    ),
                                                  ),
                                                  const SizedBox(width: 6),
                                                  Container(
                                                    padding:
                                                        const EdgeInsets.symmetric(
                                                      horizontal: 7,
                                                      vertical: 2,
                                                    ),
                                                    decoration: BoxDecoration(
                                                      color: isPreset
                                                          ? PosColors
                                                              .primaryLight
                                                          : PosColors
                                                              .surfaceMuted,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                        999,
                                                      ),
                                                    ),
                                                    child: Text(
                                                      isPreset
                                                          ? (english
                                                              ? 'Shop Unit'
                                                              : 'ဆိုင်မူလ')
                                                          : (english
                                                              ? 'Custom'
                                                              : 'ကိုယ်ပိုင်'),
                                                      style: TextStyle(
                                                        fontSize: 10.5,
                                                        fontWeight:
                                                            FontWeight.w700,
                                                        color: isPreset
                                                            ? PosColors.primary
                                                            : PosColors
                                                                .textSecondary,
                                                      ),
                                                    ),
                                                  ),
                                                  if (usedCount > 0) ...[
                                                    const SizedBox(width: 6),
                                                    Container(
                                                      padding: const EdgeInsets
                                                          .symmetric(
                                                        horizontal: 7,
                                                        vertical: 2,
                                                      ),
                                                      decoration: BoxDecoration(
                                                        color: PosColors.warning
                                                            .withValues(
                                                          alpha: 0.14,
                                                        ),
                                                        borderRadius:
                                                            BorderRadius
                                                                .circular(999),
                                                      ),
                                                      child: Text(
                                                        english
                                                            ? '$usedCount product(s)'
                                                            : 'ပစ္စည်း $usedCount ခု',
                                                        style: const TextStyle(
                                                          fontSize: 10.5,
                                                          fontWeight:
                                                              FontWeight.w700,
                                                          color:
                                                              PosColors.warning,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ],
                                              ),
                                              if (hasExtraLabel) ...[
                                                const SizedBox(height: 3),
                                                Text(
                                                  displayLabel,
                                                  style: const TextStyle(
                                                    fontSize: 12,
                                                    color:
                                                        PosColors.textSecondary,
                                                  ),
                                                ),
                                              ],
                                            ],
                                          ),
                                        ),
                                        if (canManage)
                                          IconButton(
                                            key: Key('delete_unit_$unit'),
                                            tooltip: english
                                                ? 'Delete unit'
                                                : 'ယူနစ် ဖျက်ရန်',
                                            onPressed: () => _deleteUnit(
                                              businessType: businessType,
                                              unitName: unit,
                                              usedCount: usedCount,
                                              english: english,
                                            ),
                                            icon: Icon(
                                              Icons.delete_outline_rounded,
                                              size: 20,
                                              color: usedCount > 0
                                                  ? PosColors.textMuted
                                                  : PosColors.danger,
                                            ),
                                          ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                  // Tab 2: Categories
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                english
                                    ? 'All Categories'
                                    : 'အမျိုးအစား အားလုံး',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: PosColors.textSecondary,
                                ),
                              ),
                            ),
                            if (canManage)
                              FilledButton.icon(
                                key: const Key('manage_add_category_button'),
                                onPressed: () => _addCategory(english),
                                icon: const Icon(Icons.add_rounded, size: 17),
                                label: Text(
                                  english ? 'Add Category' : 'အမျိုးအစားအသစ်',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                style: FilledButton.styleFrom(
                                  backgroundColor: PosColors.primary,
                                  foregroundColor: Colors.white,
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 14,
                                    vertical: 9,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 8),
                      Expanded(
                        child: categories.isEmpty
                            ? Center(
                                child: Text(
                                  english
                                      ? 'No categories yet.'
                                      : 'အမျိုးအစား မရှိသေးပါ။',
                                  style: const TextStyle(
                                    color: PosColors.textSecondary,
                                  ),
                                ),
                              )
                            : ListView.separated(
                                padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                                itemCount: categories.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 8),
                                itemBuilder: (_, index) {
                                  final category = categories[index];
                                  final productCount =
                                      categoryUsageCounts[category.id] ?? 0;

                                  return Container(
                                    key: Key('category_item_${category.id}'),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 10,
                                    ),
                                    decoration: BoxDecoration(
                                      color: PosColors.cardOf(context),
                                      borderRadius: BorderRadius.circular(12),
                                      border: Border.all(
                                        color: PosColors.borderOf(context),
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Container(
                                          padding: const EdgeInsets.all(7),
                                          decoration: BoxDecoration(
                                            color: PosColors.surfaceMutedOf(
                                              context,
                                            ),
                                            borderRadius:
                                                BorderRadius.circular(8),
                                          ),
                                          child: const Icon(
                                            Icons.label_outline_rounded,
                                            size: 16,
                                            color: PosColors.textSecondary,
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: Column(
                                            crossAxisAlignment:
                                                CrossAxisAlignment.start,
                                            children: [
                                              Text(
                                                category.name,
                                                style: const TextStyle(
                                                  fontSize: 14,
                                                  fontWeight: FontWeight.w700,
                                                  color: PosColors.textPrimary,
                                                ),
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                              const SizedBox(height: 2),
                                              Text(
                                                english
                                                    ? '$productCount product(s)'
                                                    : 'ပစ္စည်း $productCount ခု',
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color:
                                                      PosColors.textSecondary,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        if (canManage)
                                          IconButton(
                                            key: Key(
                                              'delete_category_${category.id}',
                                            ),
                                            tooltip: english
                                                ? 'Delete category'
                                                : 'အမျိုးအစား ဖျက်ရန်',
                                            onPressed: () => _deleteCategory(
                                              category: category,
                                              productCount: productCount,
                                              english: english,
                                            ),
                                            icon: const Icon(
                                              Icons.delete_outline_rounded,
                                              size: 20,
                                              color: PosColors.danger,
                                            ),
                                          ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
