import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../l10n/app_language.dart';
import '../l10n/ui.dart';
import '../widgets/language_toggle.dart';

import '../../data/local/app_database.dart';
import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/product_entities.dart';
import '../providers/app_update_provider.dart';
import '../providers/auth_provider.dart';
import '../providers/cart_provider.dart';
import '../providers/catalog_provider.dart';
import '../providers/credit_provider.dart';
import '../providers/di_providers.dart';
import '../providers/inventory_provider.dart';
import '../providers/printer_provider.dart';
import '../providers/purchase_provider.dart';
import '../providers/sales_provider.dart';
import '../providers/shift_provider.dart';
import '../theme/pos_theme.dart';
import '../utils/formatters.dart';
import '../widgets/app_update_dialog.dart';
import '../widgets/backup_restore_dialog.dart';
import '../widgets/barcode_label_print_dialog.dart';
import '../widgets/camera_scanner_sheet.dart';
import '../widgets/cart_panel.dart';
import '../widgets/checkout_dialog.dart';
import '../widgets/credit_ledger_dialog.dart';
import '../widgets/hid_barcode_listener.dart';
import '../widgets/low_stock_alert_dialog.dart';
import '../widgets/pin_dialogs.dart';
import '../widgets/printer_settings_dialog.dart';
import '../widgets/receipt_dialog.dart';
import '../widgets/product_photo.dart';
import '../widgets/shop_receipt_profile_dialog.dart';
import '../widgets/shift_dialogs.dart';
import '../widgets/sync_status_dialog.dart';
import '../widgets/variant_picker_dialog.dart';
import 'accounts_payable_screen.dart';
import 'inventory_screen.dart';
import 'purchase_orders_screen.dart';
import 'reports_screen.dart';
import 'sales_history_screen.dart';
import 'suppliers_screen.dart';

enum _PosTab {
  register('အရောင်းကောင်တာ', 'အရောင်း', Icons.point_of_sale_outlined),
  history('အရောင်းပြေစာများ', 'ပြေစာ', Icons.receipt_long_outlined),
  inventory('ကုန်ပစ္စည်းစာရင်း', 'Stock', Icons.inventory_2_outlined),
  suppliers('ပစ္စည်းပေးသွင်းသူများ', 'Supplier', Icons.local_shipping_outlined),
  purchaseOrders('အဝယ်အော်ဒါ (PO)', 'PO', Icons.shopping_cart_checkout),
  accountsPayable(
    'ပေးရန်ကျန် (AP)',
    'AP',
    Icons.request_quote_outlined,
  ),
  reports('အရောင်းအစီရင်ခံစာ', 'အစီရင်ခံ', Icons.analytics_outlined),
  credit('ဖောက်သည်အကြွေး', 'အကြွေး', Icons.account_balance_wallet_outlined),
  shift('ဆိုင်းနှင့် ငွေသား', 'ဆိုင်း', Icons.savings_outlined);

  const _PosTab(this.label, this.compactLabel, this.icon);
  final String label;
  final String compactLabel;
  final IconData icon;
}

class PosScreen extends ConsumerStatefulWidget {
  const PosScreen({super.key});

  @override
  ConsumerState<PosScreen> createState() => _PosScreenState();
}

class _PosScreenState extends ConsumerState<PosScreen>
    with WidgetsBindingObserver {
  final _searchController = TextEditingController();
  _PosTab _activeTab = _PosTab.register;
  bool _tabletRailExpanded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(() {
      ref.read(printerNotifierProvider.notifier).loadConnected();
      ref.read(appUpdateNotifierProvider.notifier).checkForUpdate();
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final legacyPending = ref.read(authNotifierProvider).legacyDataPending;
      if (legacyPending != null) {
        _showLegacyDataNotice(legacyPending);
      }
    });
  }

  Future<void> _showLegacyDataNotice(LegacyDatabaseReport report) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const Key('legacy_data_notice_dialog'),
        title: const Text('အကောင့်အဟောင်း ဒေတာ တွေ့ရသည်'),
        content: Text(
          'ဤစက်တွင် အကောင့်အဟောင်း၏ ဒေတာ (ပစ္စည်း ${report.productCount} မျိုး၊ '
          'အရောင်း ${report.saleCount} ခု) ရှိသည်။ ပိုင်ရှင်အကောင့်ဖြစ်ကြောင်း '
          'အတည်ပြုနိုင်ခြင်း မရှိသဖြင့် ဤအကောင့်သို့ မကူးထားပါ။',
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('သိပါပြီ'),
          ),
        ],
      ),
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      ref.read(authNotifierProvider.notifier).checkAccountValidity();
      ref.read(salesNotifierProvider.notifier).probeConnectivityAndAutoSync();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchController.dispose();
    super.dispose();
  }

  void _showToast(String message, {bool isError = false}) {
    final messenger = ScaffoldMessenger.of(context);
    final screenWidth = MediaQuery.sizeOf(context).width;
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message),
        backgroundColor: isError ? PosColors.danger : PosColors.textPrimary,
        behavior: SnackBarBehavior.floating,
        width: screenWidth >= 840 ? 380 : null,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _onTapProduct(Product product) {
    final error = ref
        .read(cartNotifierProvider.notifier)
        .addProductToCart(product);
    if (error != null) {
      _showToast(error, isError: true);
    }
  }

  void _handleScannedBarcode(String rawCode) {
    final code = rawCode.trim();
    if (code.isEmpty) return;
    final feedback = ref.read(scanFeedbackProvider);
    final error = ref
        .read(cartNotifierProvider.notifier)
        .scanBarcodeOrSku(code);
    if (error != null) {
      feedback.playError();
      _showToast(error, isError: true);
    } else {
      feedback.playSuccess();
      _showToast('"$code" ကို ဈေးခြင်းတောင်းထဲ ထည့်ပြီးပါပြီ');
    }
  }

  Future<void> _openBarcodeScannerDialog() async {
    final sampleProducts = ref
        .read(catalogNotifierProvider)
        .products
        .take(4)
        .toList();
    final outcome = await showDialog<BarcodeScanSessionOutcome>(
      context: context,
      builder: (_) => BarcodeScanDialog(sampleProducts: sampleProducts),
    );

    if (!mounted || outcome == null || outcome.addedCount <= 0) return;
    if (!outcome.wasContinuous && outcome.lastScannedCode != null) {
      _showToast(
        '"${outcome.lastScannedCode}" ကို ဈေးခြင်းတောင်းထဲ ထည့်ပြီးပါပြီ',
      );
    } else {
      _showToast(
        'ပစ္စည်း ${outcome.addedCount} ခု ဈေးခြင်းတောင်းထဲ ထည့်ပြီးပါပြီ',
      );
    }
  }

  Future<void> _openPrinterSettings() async {
    await showDialog<void>(
      context: context,
      builder: (_) => const PrinterSettingsDialog(),
    );
  }

  Future<void> _checkForUpdateManually() async {
    final msg = await ref
        .read(appUpdateNotifierProvider.notifier)
        .checkForUpdate(manual: true);
    if (!mounted) return;
    final updateState = ref.read(appUpdateNotifierProvider);
    if (updateState.hasUpdate) {
      await showAppUpdateDialog(
        context,
        currentVersion: updateState.currentVersion,
        updateInfo: updateState.availableUpdate!,
        isForceUpdate: updateState.isForceUpdate,
      );
    } else if (msg != null) {
      _showToast(msg);
    }
  }

  Future<void> _openShopReceiptProfile() async {
    await showShopReceiptProfileDialog(context);
  }

  Future<void> _openCheckout({bool closeMobileSheet = false}) async {
    final cartState = ref.read(cartNotifierProvider);
    final cartNotifier = ref.read(cartNotifierProvider.notifier);
    if (cartState.cart.isEmpty) return;

    final auth = ref.read(authNotifierProvider);
    if (!auth.canMakeSale) {
      _showToast(auth.accountStatusMessage, isError: true);
      return;
    }

    var hasOpenShift = ref.read(shiftNotifierProvider).hasOpenShift;
    if (!hasOpenShift) {
      await ref.read(shiftNotifierProvider.notifier).refreshShiftState();
      if (!mounted) return;
      hasOpenShift = ref.read(shiftNotifierProvider).hasOpenShift;
    }
    if (!hasOpenShift) {
      final shouldOpenShift = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          key: const Key('shift_required_dialog'),
          title: const Text('ဆိုင်း (Shift) ဖွင့်ထားခြင်း မရှိသေးပါ'),
          content: const Text(
            'အရောင်းမပြုလုပ်မီ အဖွင့်ငွေ (Opening Cash) ထည့်သွင်း၍ Shift ဖွင့်ရန် လိုအပ်ပါသည်။',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('မလုပ်တော့ပါ'),
            ),
            FilledButton.icon(
              key: const Key('open_shift_from_checkout_button'),
              onPressed: () => Navigator.of(ctx).pop(true),
              icon: const Icon(Icons.lock_open_outlined, size: 18),
              label: const Text('Shift ဖွင့်မည်'),
            ),
          ],
        ),
      );
      if (shouldOpenShift != true || !mounted) return;
      final opened = await showOpenShiftDialog(context);
      if (opened == null || !mounted) return;
    }

    final totals = ref.read(cartTotalsProvider);
    final customers = ref.read(catalogNotifierProvider).customers;

    final outcome = await showDialog<CheckoutOutcome>(
      context: context,
      builder: (_) => CheckoutDialog(
        totalDue: totals.grandTotal,
        isSubmitting: cartState.isSubmittingSale,
        customers: customers,
        initialCustomer: cartState.selectedCustomer,
      ),
    );

    if (outcome == null || outcome.payments.isEmpty) return;
    final receipt = await cartNotifier.completeSale(
      payments: outcome.payments,
      overrideCustomer: outcome.customer,
    );

    if (!mounted) return;
    if (receipt == null) {
      _showToast(
        ref.read(cartNotifierProvider).errorMessage ??
            'အရောင်းမှတ်တမ်းတင်၍ မရပါ။',
        isError: true,
      );
      return;
    }

    if (closeMobileSheet && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }

    await showDialog<void>(
      context: context,
      builder: (_) => ReceiptDialog(receipt: receipt),
    );

    if (!mounted) return;
    final soldIds = receipt.items.map((i) => i.productId).toSet();
    final newlyLow = ref
        .read(inventoryNotifierProvider)
        .lowStockItems
        .where((i) => soldIds.contains(i.productId))
        .toList();
    if (newlyLow.isNotEmpty) {
      final first = newlyLow.first;
      _showToast(
        'Stock သတိပေးချက်: ${first.name} (${formatQty(first.qtyOnHand)} ${first.baseUnitName} ကျန်)',
        isError: first.isOutOfStock,
      );
    }
  }

  Future<void> _openMobileCartSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) {
        return FractionallySizedBox(
          heightFactor: 0.88,
          child: CartPanel(
            showHeaderClose: true,
            onShowMessage: (msg) => _showToast(msg, isError: true),
            onChargePressed: () => _openCheckout(closeMobileSheet: true),
          ),
        );
      },
    );
  }

  Widget _drawerSectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w800,
          letterSpacing: 0.6,
          color: PosColors.textMuted,
        ),
      ),
    );
  }

  Widget _navEntry({
    required Key key,
    required bool isDrawer,
    required bool expanded,
    required IconData icon,
    required String title,
    required String compactTitle,
    required VoidCallback onTap,
    bool selected = false,
    Color? iconColor,
    Color? titleColor,
    Widget? badgeIcon,
  }) {
    final effectiveAction = isDrawer
        ? () {
            Navigator.of(context).pop();
            onTap();
          }
        : onTap;

    final resolvedIconColor = selected
        ? PosColors.primary
        : (iconColor ?? PosColors.textSecondary);

    final Widget iconWidget =
        badgeIcon ??
        Icon(icon, size: expanded ? 20 : 19, color: resolvedIconColor);

    if (!expanded) {
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
        child: Tooltip(
          message: tr(title),
          child: InkWell(
            key: key,
            borderRadius: BorderRadius.circular(12),
            onTap: effectiveAction,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOutCubic,
                    width: 48,
                    height: 30,
                    decoration: BoxDecoration(
                      color: selected
                          ? PosColors.primary
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(10),
                      boxShadow: selected ? PosShadows.primaryGlow : null,
                    ),
                    alignment: Alignment.center,
                    child: selected && badgeIcon == null
                        ? Icon(icon, size: 19, color: Colors.white)
                        : iconWidget,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    compactTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 10.5,
                      height: 1.15,
                      fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
                      color: selected
                          ? PosColors.primaryDark
                          : (titleColor ?? PosColors.textSecondary),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: ListTile(
        key: key,
        selected: selected,
        selectedColor: PosColors.primaryDark,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        visualDensity: VisualDensity.compact,
        horizontalTitleGap: 12,
        minLeadingWidth: 36,
        leading: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: selected ? PosColors.primary : PosColors.surfaceMuted,
            borderRadius: BorderRadius.circular(10),
            boxShadow: selected ? PosShadows.primaryGlow : null,
          ),
          alignment: Alignment.center,
          child: selected && badgeIcon == null
              ? Icon(icon, size: 20, color: Colors.white)
              : iconWidget,
        ),
        title: Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 13.5,
            height: 1.3,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            color: selected
                ? PosColors.primaryDark
                : (titleColor ?? PosColors.textPrimary),
          ),
        ),
        onTap: effectiveAction,
      ),
    );
  }

  List<Widget> _buildUnifiedMenuItems({
    required bool isDrawer,
    required bool expanded,
    required bool isEnglish,
    required bool canManagePurchases,
    required bool hasOpenShift,
    required int lowStockCount,
    required ({int receivable, int indebted}) creditSummary,
    required bool showSync,
    required ({
      int pendingSyncCount,
      int needsAttentionCount,
      SyncHealthStatus overallStatus,
      int receiptCount,
    })
    salesSummary,
    required VoidCallback onLogout,
  }) {
    Key tabKey(_PosTab tab) =>
        Key(isDrawer ? 'drawer_tab_${tab.name}' : 'nav_tab_${tab.name}');

    Widget tabItem(_PosTab tab, {Widget? badgeIcon}) {
      return _navEntry(
        key: tabKey(tab),
        isDrawer: isDrawer,
        expanded: expanded,
        icon: tab.icon,
        badgeIcon: badgeIcon,
        title: tab.label,
        compactTitle: tab.compactLabel,
        selected: _activeTab == tab,
        onTap: () => _selectTab(tab),
      );
    }

    Widget divider() => Padding(
      padding: EdgeInsets.symmetric(
        vertical: expanded ? 8 : 4,
        horizontal: expanded ? 0 : 12,
      ),
      child: const Divider(),
    );

    final creditSelected = _activeTab == _PosTab.credit;
    final shiftSelected = _activeTab == _PosTab.shift;
    final inventorySelected = _activeTab == _PosTab.inventory;

    return [
      if (expanded)
        _drawerSectionLabel(
          isEnglish ? 'POINT OF SALE' : 'အရောင်းစနစ်',
        ),
      tabItem(_PosTab.register),
      tabItem(_PosTab.history),
      _navEntry(
        key: Key(isDrawer ? 'drawer_credit_ledger' : 'credit_ledger_button'),
        isDrawer: isDrawer,
        expanded: expanded,
        icon: Icons.account_balance_wallet_outlined,
        iconColor: PosColors.primary,
        selected: creditSelected,
        badgeIcon: Badge(
          isLabelVisible: creditSummary.indebted > 0,
          backgroundColor: PosColors.danger,
          label: Text('${creditSummary.indebted}'),
          child: Icon(
            Icons.account_balance_wallet_outlined,
            size: expanded ? 20 : 19,
            color: creditSelected ? Colors.white : PosColors.textSecondary,
          ),
        ),
        title: creditSummary.indebted > 0
            ? (isEnglish
                  ? 'Receivables (${formatMmk(creditSummary.receivable)})'
                  : 'ဖောက်သည်အကြွေး (${formatMmk(creditSummary.receivable)})')
            : (isEnglish ? 'Receivables (AR)' : 'ဖောက်သည်အကြွေး'),
        compactTitle: _PosTab.credit.compactLabel,
        onTap: () => _selectTab(_PosTab.credit),
      ),
      divider(),
      if (expanded)
        _drawerSectionLabel(
          isEnglish ? 'FINANCE & ANALYTICS' : 'ငွေစာရင်းနှင့် သုံးသပ်ချက်',
        ),
      _navEntry(
        key: Key(isDrawer ? 'drawer_shift_drawer' : 'nav_tab_shift'),
        isDrawer: isDrawer,
        expanded: expanded,
        icon: hasOpenShift ? Icons.lock_open_outlined : Icons.savings_outlined,
        iconColor: hasOpenShift ? PosColors.success : PosColors.warning,
        selected: shiftSelected,
        badgeIcon: Badge(
          smallSize: 8,
          backgroundColor: hasOpenShift ? PosColors.success : PosColors.warning,
          child: Icon(
            hasOpenShift ? Icons.lock_open_outlined : Icons.savings_outlined,
            size: expanded ? 20 : 19,
            color: shiftSelected
                ? Colors.white
                : (hasOpenShift ? PosColors.success : PosColors.warning),
          ),
        ),
        title: hasOpenShift
            ? (isEnglish
                  ? 'Shift & Drawer (Open)'
                  : 'ဆိုင်းနှင့် ငွေသား (ဖွင့်ထား)')
            : (isEnglish ? 'Open Shift' : 'ဆိုင်းဖွင့်ရန်'),
        compactTitle: _PosTab.shift.compactLabel,
        onTap: () => _selectTab(_PosTab.shift),
      ),
      tabItem(_PosTab.reports),
      _navEntry(
        key: Key(isDrawer ? 'drawer_cash_in_out' : 'nav_action_cash_in_out'),
        isDrawer: isDrawer,
        expanded: expanded,
        icon: Icons.swap_horiz_outlined,
        title: isEnglish ? 'Cash In / Out' : 'ငွေသွင်း / ငွေထုတ်',
        compactTitle: isEnglish ? 'Cash' : 'အသေးသုံး',
        onTap: () {
          if (hasOpenShift) {
            showCashMovementDialog(context);
          } else {
            _selectTab(_PosTab.shift);
          }
        },
      ),
      divider(),
      if (expanded)
        _drawerSectionLabel(
          isEnglish ? 'INVENTORY & SUPPLY' : 'ကုန်ပစ္စည်းနှင့် အဝယ်',
        ),
      tabItem(
        _PosTab.inventory,
        badgeIcon: lowStockCount > 0
            ? Badge(
                backgroundColor: PosColors.warning,
                label: Text('$lowStockCount'),
                child: Icon(
                  _PosTab.inventory.icon,
                  size: expanded ? 20 : 19,
                  color: inventorySelected
                      ? Colors.white
                      : PosColors.textSecondary,
                ),
              )
            : null,
      ),
      if (canManagePurchases) ...[
        tabItem(_PosTab.purchaseOrders),
        tabItem(_PosTab.suppliers),
        tabItem(_PosTab.accountsPayable),
        _navEntry(
          key: Key(
            isDrawer ? 'drawer_barcode_labels' : 'nav_action_barcode_labels',
          ),
          isDrawer: isDrawer,
          expanded: expanded,
          icon: Icons.qr_code_2,
          title: isEnglish ? 'Barcode Labels' : 'Barcode စတစ်ကာ',
          compactTitle: isEnglish ? 'Labels' : 'စတစ်ကာ',
          onTap: () => showBarcodeLabelPrintDialog(context),
        ),
      ],
      divider(),
      if (expanded)
        _drawerSectionLabel(
          isEnglish ? 'ADMINISTRATION' : 'စနစ်နှင့် ဆက်တင်',
        ),
      _navEntry(
        key: Key(
          isDrawer ? 'drawer_switch_staff_pin' : 'nav_action_switch_staff_pin',
        ),
        isDrawer: isDrawer,
        expanded: expanded,
        icon: Icons.pin_outlined,
        title: isEnglish
            ? 'Switch Staff (PIN)'
            : 'PIN ဖြင့် ဝန်ထမ်းပြောင်းမည်',
        compactTitle: isEnglish ? 'Staff' : 'ဝန်ထမ်း',
        onTap: () => showStaffPinSwitchDialog(context),
      ),
      if (showSync)
        _navEntry(
          key: Key(isDrawer ? 'drawer_sync_status' : 'nav_action_sync_status'),
          isDrawer: isDrawer,
          expanded: expanded,
          icon: salesSummary.needsAttentionCount > 0
              ? Icons.error_outline
              : salesSummary.pendingSyncCount > 0
              ? Icons.cloud_upload_outlined
              : Icons.cloud_done_outlined,
          iconColor: syncHealthColor(salesSummary.overallStatus),
          title:
              'Sync: ${salesSummary.overallStatus.label}'
              '${salesSummary.pendingSyncCount > 0 ? ' (${salesSummary.pendingSyncCount})' : ''}',
          compactTitle: 'Sync',
          onTap: () => showSyncStatusDialog(context),
        ),
      _navEntry(
        key: Key(
          isDrawer ? 'drawer_backup_restore' : 'nav_action_backup_restore',
        ),
        isDrawer: isDrawer,
        expanded: expanded,
        icon: Icons.backup_outlined,
        title: isEnglish ? 'Backup & Restore' : 'ဒေတာသိမ်းဆည်းမှု',
        compactTitle: 'Backup',
        onTap: () => showBackupRestoreDialog(context),
      ),
      _navEntry(
        key: Key(
          isDrawer
              ? 'drawer_shop_receipt_profile'
              : 'nav_action_shop_receipt_profile',
        ),
        isDrawer: isDrawer,
        expanded: expanded,
        icon: Icons.storefront_outlined,
        title: isEnglish ? 'Shop & Receipt' : 'ဆိုင်နှင့် ပြေစာပုံစံ',
        compactTitle: isEnglish ? 'Shop' : 'ဆိုင်',
        onTap: _openShopReceiptProfile,
      ),
      _navEntry(
        key: Key(isDrawer ? 'drawer_printer_tax' : 'nav_action_printer_tax'),
        isDrawer: isDrawer,
        expanded: expanded,
        icon: Icons.print_outlined,
        title: isEnglish ? 'Printer & Tax' : 'Printer နှင့် အခွန်',
        compactTitle: 'Printer',
        onTap: _openPrinterSettings,
      ),
      _navEntry(
        key: Key(
          isDrawer ? 'drawer_language_toggle' : 'nav_action_language_toggle',
        ),
        isDrawer: isDrawer,
        expanded: expanded,
        icon: Icons.translate_rounded,
        title: isEnglish ? 'Language: English' : 'ဘာသာစကား: မြန်မာ',
        compactTitle: isEnglish ? 'EN' : 'မြန်မာ',
        onTap: () => ref.read(appLanguageProvider.notifier).toggle(),
      ),
      divider(),
      _navEntry(
        key: Key(isDrawer ? 'drawer_logout' : 'nav_action_logout'),
        isDrawer: isDrawer,
        expanded: expanded,
        icon: Icons.logout,
        iconColor: PosColors.danger,
        titleColor: PosColors.danger,
        title: 'အကောင့်မှ ထွက်မည်',
        compactTitle: 'ထွက်မည်',
        onTap: onLogout,
      ),
    ];
  }

  void _selectTab(_PosTab tab) {
    setState(() {
      _activeTab = tab;
    });
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(authNotifierProvider.select((s) => s.session))!;
    final license = ref.watch(authNotifierProvider.select((s) => s.license));
    final licenseNotice = license?.noticeAt(DateTime.now());
    final useLive = ref.watch(
      authNotifierProvider.select((s) => s.useLiveServer),
    );
    final showSync = useLive && ref.watch(serverPosSyncEnabledProvider);
    final salesSummary = ref.watch(
      salesNotifierProvider.select(
        (s) => (
          pendingSyncCount: s.pendingSyncCount,
          needsAttentionCount: s.needsAttentionCount,
          overallStatus: s.overallStatus,
          receiptCount: s.salesHistory.length,
        ),
      ),
    );
    final hasOpenShift = ref.watch(
      shiftNotifierProvider.select((s) => s.hasOpenShift),
    );
    final lowStockCount = ref.watch(
      inventoryNotifierProvider.select((s) => s.lowStockItems.length),
    );
    final creditSummary = ref.watch(
      creditNotifierProvider.select(
        (s) =>
            (receivable: s.totalReceivable, indebted: s.indebtedCustomerCount),
      ),
    );
    final authNotifier = ref.read(authNotifierProvider.notifier);
    final counter = session.counter;
    final isEnglish = ref.watch(appLanguageProvider) == AppLanguage.en;

    return LayoutBuilder(
      builder: (context, constraints) {
        final orientation = MediaQuery.orientationOf(context);
        final isTabletLandscape =
            constraints.maxWidth >= 840 ||
            (constraints.maxWidth >= 720 &&
                orientation == Orientation.landscape);
        final showRegisterCartBar =
            !isTabletLandscape && _activeTab == _PosTab.register;
        final canManagePurchases =
            session.role.canManageSuppliersAndPurchases;

        return HidBarcodeListener(
          enabled: _activeTab == _PosTab.register,
          onBarcodeScanned: _handleScannedBarcode,
          child: Scaffold(
            drawer: isTabletLandscape
                ? null
                : Drawer(
                    key: const Key('phone_navigation_drawer'),
                    width: 304,
                    shape: const RoundedRectangleBorder(
                      borderRadius: BorderRadius.horizontal(
                        right: Radius.circular(24),
                      ),
                    ),
                    child: SafeArea(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
                            decoration: const BoxDecoration(
                              gradient: LinearGradient(
                                colors: [
                                  PosColors.primary,
                                  PosColors.primaryDark,
                                ],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.only(
                                bottomRight: Radius.circular(24),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      width: 44,
                                      height: 44,
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(
                                          alpha: 0.16,
                                        ),
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: const Icon(
                                        Icons.storefront_outlined,
                                        color: Colors.white,
                                        size: 24,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            session.shop.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 17,
                                              fontWeight: FontWeight.w700,
                                              color: Colors.white,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            counter.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12.5,
                                              fontWeight: FontWeight.w600,
                                              color: Colors.white.withValues(
                                                alpha: 0.85,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 14),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 7,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: 0.14),
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Row(
                                    children: [
                                      const Icon(
                                        Icons.person_outline_rounded,
                                        size: 16,
                                        color: Colors.white,
                                      ),
                                      const SizedBox(width: 6),
                                      Expanded(
                                        child: Text(
                                          '${session.fullName} • ${session.role.label}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w500,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: ListView(
                              padding: const EdgeInsets.fromLTRB(
                                12,
                                12,
                                12,
                                16,
                              ),
                              children: _buildUnifiedMenuItems(
                                isDrawer: true,
                                expanded: true,
                                isEnglish: isEnglish,
                                canManagePurchases: canManagePurchases,
                                hasOpenShift: hasOpenShift,
                                lowStockCount: lowStockCount,
                                creditSummary: creditSummary,
                                showSync: showSync,
                                salesSummary: salesSummary,
                                onLogout: authNotifier.logout,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
            appBar: AppBar(
              leading: isTabletLandscape
                  ? IconButton(
                      key: const Key('tablet_nav_rail_toggle'),
                      tooltip: _tabletRailExpanded
                          ? tr('Menu ခေါက်သိမ်းရန်')
                          : tr('Menu အကျယ်ချဲ့ရန်'),
                      onPressed: () {
                        setState(
                          () => _tabletRailExpanded = !_tabletRailExpanded,
                        );
                      },
                      icon: Icon(
                        _tabletRailExpanded
                            ? Icons.menu_open_rounded
                            : Icons.menu_rounded,
                      ),
                    )
                  : null,
              titleSpacing: isTabletLandscape ? 8 : 4,
              toolbarHeight: isTabletLandscape ? null : 62,
              title: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    session.shop.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${counter.name} • ${session.fullName} (${session.role.label})',
                    maxLines: isTabletLandscape ? 1 : 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      height: 1.2,
                      color: PosColors.textSecondary,
                    ),
                  ),
                ],
              ),
              actions: [
                if (isTabletLandscape && lowStockCount > 0)
                  IconButton(
                    key: const Key('low_stock_alert_button'),
                    tooltip: 'Stock နည်းနေသော ပစ္စည်းများ ($lowStockCount)',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => showLowStockAlertDialog(
                      context,
                      onGoToInventory: () => _selectTab(_PosTab.inventory),
                    ),
                    icon: Badge(
                      backgroundColor: PosColors.warning,
                      label: Text('$lowStockCount'),
                      child: const Icon(Icons.notifications_active_outlined),
                    ),
                  ),
                if (isTabletLandscape)
                  IconButton(
                    key: const Key('shift_drawer_button'),
                    visualDensity: VisualDensity.compact,
                    tooltip: hasOpenShift
                        ? 'ဆိုင်းနှင့် ငွေသားအံဆွဲ (X/Z-Report & Cash In/Out)'
                        : 'ဆိုင်ဖွင့်ရန် (Opening Cash)',
                    onPressed: () => _selectTab(_PosTab.shift),
                    color: _activeTab == _PosTab.shift
                        ? PosColors.primary
                        : null,
                    icon: Badge(
                      smallSize: 8,
                      backgroundColor: hasOpenShift
                          ? PosColors.success
                          : PosColors.warning,
                      child: const Icon(Icons.savings_outlined),
                    ),
                  ),
                if (isTabletLandscape)
                  IconButton(
                    key: const Key('switch_staff_pin_button'),
                    tooltip: 'PIN ဖြင့် ဝန်ထမ်းပြောင်းဝင်ရန်',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => showStaffPinSwitchDialog(context),
                    icon: const Icon(Icons.badge_outlined),
                  ),
                if (isTabletLandscape)
                  IconButton(
                    key: const Key('tablet_backup_restore_button'),
                    tooltip: 'Backup / Restore',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => showBackupRestoreDialog(context),
                    icon: const Icon(Icons.backup_outlined),
                  ),
                if (showSync)
                  const Padding(
                    padding: EdgeInsets.only(right: 4),
                    child: SyncStatusPill(compact: true),
                  ),
                const Padding(
                  padding: EdgeInsets.only(right: 2),
                  child: LanguageToggleButton(),
                ),
                PopupMenuButton<String>(
                  key: const Key('pos_account_menu'),
                  tooltip: 'ဆက်လက်လုပ်ဆောင်ရန်',
                  onSelected: (value) {
                    if (value == 'recent_receipts') {
                      _selectTab(_PosTab.history);
                    } else if (value == 'low_stock') {
                      showLowStockAlertDialog(
                        context,
                        onGoToInventory: () => _selectTab(_PosTab.inventory),
                      );
                    } else if (value == 'credit_ledger') {
                      _selectTab(_PosTab.credit);
                    } else if (value == 'purchase_orders') {
                      _selectTab(_PosTab.purchaseOrders);
                    } else if (value == 'suppliers_ap') {
                      _selectTab(_PosTab.suppliers);
                    } else if (value == 'accounts_payable') {
                      _selectTab(_PosTab.accountsPayable);
                    } else if (value == 'barcode_labels') {
                      showBarcodeLabelPrintDialog(context);
                    } else if (value == 'shift_drawer') {
                      _selectTab(_PosTab.shift);
                    } else if (value == 'cash_in_out') {
                      if (hasOpenShift) {
                        showCashMovementDialog(context);
                      } else {
                        _selectTab(_PosTab.shift);
                      }
                    } else if (value == 'switch_staff_pin') {
                      showStaffPinSwitchDialog(context);
                    } else if (value == 'backup_restore') {
                      showBackupRestoreDialog(context);
                    } else if (value == 'shop_profile') {
                      _openShopReceiptProfile();
                    } else if (value == 'printer_tax') {
                      _openPrinterSettings();
                    } else if (value == 'check_update') {
                      _checkForUpdateManually();
                    } else if (value == 'logout') {
                      authNotifier.logout();
                    }
                  },
                  itemBuilder: (_) => [
                    if (!isTabletLandscape)
                      PopupMenuItem(
                        value: 'recent_receipts',
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Badge(
                            isLabelVisible: salesSummary.receiptCount > 0,
                            label: Text('${salesSummary.receiptCount}'),
                            child: const Icon(Icons.receipt_long_outlined),
                          ),
                          title: Text(
                            salesSummary.receiptCount > 0
                                ? 'ပြေစာမှတ်တမ်း (${salesSummary.receiptCount})'
                                : 'ပြေစာမှတ်တမ်း',
                          ),
                        ),
                      ),
                    if (!isTabletLandscape && lowStockCount > 0)
                      PopupMenuItem(
                        value: 'low_stock',
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Badge(
                            backgroundColor: PosColors.warning,
                            label: Text('$lowStockCount'),
                            child: const Icon(
                              Icons.notifications_active_outlined,
                            ),
                          ),
                          title: Text('Stock နည်းသတိပေးချက် ($lowStockCount)'),
                        ),
                      ),
                    if (!isTabletLandscape)
                      PopupMenuItem(
                        value: 'shift_drawer',
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Badge(
                            smallSize: 8,
                            backgroundColor: hasOpenShift
                                ? PosColors.success
                                : PosColors.warning,
                            child: const Icon(Icons.savings_outlined),
                          ),
                          title: Text(
                            hasOpenShift
                                ? 'ဆိုင်းနှင့် ငွေသားအံဆွဲ'
                                : 'ဆိုင်ဖွင့်ရန် (Opening Cash)',
                          ),
                        ),
                      ),
                    const PopupMenuItem(
                      value: 'credit_ledger',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.account_balance_wallet_outlined),
                        title: Text('အကြွေးစာရင်း'),
                      ),
                    ),
                    if (canManagePurchases) ...[
                      const PopupMenuItem(
                        value: 'purchase_orders',
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.shopping_cart_checkout),
                          title: Text('အဝယ်အော်ဒါ (PO)'),
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'suppliers_ap',
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.local_shipping_outlined),
                          title: Text('Supplier များ'),
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'accounts_payable',
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.request_quote_outlined),
                          title: Text('ပေးရန်ကျန်ငွေ (AP)'),
                        ),
                      ),
                      const PopupMenuItem(
                        value: 'barcode_labels',
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(Icons.qr_code_2),
                          title: Text('Barcode စတစ်ကာ ထုတ်ရန်'),
                        ),
                      ),
                    ],
                    if (isTabletLandscape)
                      PopupMenuItem(
                        value: 'shift_drawer',
                        child: ListTile(
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          leading: Icon(
                            hasOpenShift
                                ? Icons.summarize_outlined
                                : Icons.lock_open_outlined,
                          ),
                          title: Text(
                            hasOpenShift
                                ? 'ဆိုင်းစာရင်း (X/Z-Report)'
                                : 'ဆိုင်ဖွင့်ရန် (Shift Open)',
                          ),
                        ),
                      ),
                    const PopupMenuItem(
                      value: 'cash_in_out',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.swap_horiz_outlined),
                        title: Text('ငွေသွင်း / ငွေထုတ် (အသေးသုံး)'),
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'switch_staff_pin',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.pin_outlined),
                        title: Text('PIN ဖြင့် ဝန်ထမ်းပြောင်းမည်'),
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'backup_restore',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.backup_outlined),
                        title: Text('Backup / Restore'),
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'shop_profile',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.storefront_outlined),
                        title: Text('ဆိုင်အချက်အလက် / ပြေစာ'),
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'printer_tax',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.print_outlined),
                        title: Text('Printer နှင့် အခွန်'),
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'check_update',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.system_update_outlined),
                        title: Text('Update စစ်ဆေးမည်'),
                      ),
                    ),
                    const PopupMenuItem(
                      value: 'logout',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.logout, color: PosColors.danger),
                        title: Text('အကောင့်မှ ထွက်မည်'),
                      ),
                    ),
                  ],
                  icon: const Icon(Icons.more_vert),
                ),
                const SizedBox(width: 4),
              ],
              bottom: const PreferredSize(
                preferredSize: Size.fromHeight(1),
                child: Divider(height: 1, color: PosColors.border),
              ),
            ),
            body: Column(
              children: [
                if (licenseNotice != null)
                  Container(
                    width: double.infinity,
                    color: Colors.amber.shade100,
                    padding: const EdgeInsets.all(12),
                    child: Text(licenseNotice),
                  ),
                const AppUpdateBanner(),
                Expanded(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (isTabletLandscape)
                        AnimatedContainer(
                          key: const Key('tablet_navigation_rail'),
                          duration: const Duration(milliseconds: 180),
                          curve: Curves.easeOutCubic,
                          width: _tabletRailExpanded ? 252 : 86,
                          foregroundDecoration: const BoxDecoration(
                            border: Border(
                              right: BorderSide(color: PosColors.border),
                            ),
                          ),
                          child: Material(
                            color: Colors.white,
                            child: SafeArea(
                              top: false,
                              right: false,
                              child: LayoutBuilder(
                                builder: (context, railBox) {
                                  final showExpanded = railBox.maxWidth >= 180;
                                  final menuItems = _buildUnifiedMenuItems(
                                    isDrawer: false,
                                    expanded: showExpanded,
                                    isEnglish: isEnglish,
                                    canManagePurchases: canManagePurchases,
                                    hasOpenShift: hasOpenShift,
                                    lowStockCount: lowStockCount,
                                    creditSummary: creditSummary,
                                    showSync: showSync,
                                    salesSummary: salesSummary,
                                    onLogout: authNotifier.logout,
                                  );
                                  if (!showExpanded &&
                                      railBox.maxHeight >= 660) {
                                    return Align(
                                      alignment: Alignment.topCenter,
                                      child: FittedBox(
                                        fit: BoxFit.scaleDown,
                                        alignment: Alignment.topCenter,
                                        child: SizedBox(
                                          width: railBox.maxWidth,
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 6,
                                            ),
                                            child: Column(
                                              mainAxisSize: MainAxisSize.min,
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.stretch,
                                              children: menuItems,
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  }
                                  return ListView(
                                    padding: EdgeInsets.fromLTRB(
                                      showExpanded ? 10 : 0,
                                      8,
                                      showExpanded ? 10 : 0,
                                      12,
                                    ),
                                    children: menuItems,
                                  );
                                },
                              ),
                            ),
                          ),
                        ),
                      Expanded(
                        child: switch (_activeTab) {
                          _PosTab.register => Column(
                            children: [
                              if (!hasOpenShift)
                                _ShiftClosedTopBanner(
                                  onOpen: () =>
                                      showOpenShiftDialog(context),
                                ),
                              Expanded(
                                child: isTabletLandscape
                                    ? _TabletSplitRegisterLayout(
                                        searchController: _searchController,
                                        onScanPressed:
                                            _openBarcodeScannerDialog,
                                        onTapProduct: _onTapProduct,
                                        onShowMessage: (msg) =>
                                            _showToast(msg, isError: true),
                                        onChargePressed: () => _openCheckout(),
                                      )
                                    : _PhoneRegisterLayout(
                                        searchController: _searchController,
                                        onScanPressed:
                                            _openBarcodeScannerDialog,
                                        onTapProduct: _onTapProduct,
                                      ),
                              ),
                            ],
                          ),
                          _PosTab.history => const SalesHistoryView(),
                          _PosTab.inventory => InventoryView(
                            initialSection: InventorySection.stock,
                            showSections: isTabletLandscape,
                          ),
                          _PosTab.suppliers => const SuppliersScreen(),
                          _PosTab.purchaseOrders =>
                            const PurchaseOrdersScreen(),
                          _PosTab.accountsPayable =>
                            const AccountsPayableScreen(),
                          _PosTab.reports => const ReportsView(),
                          _PosTab.credit => const CreditLedgerPage(),
                          _PosTab.shift => const ShiftHubView(),
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
            bottomNavigationBar: showRegisterCartBar
                ? _MobileCartBar(
                    key: const Key('mobile_cart_bar'),
                    onTapCart: _openMobileCartSheet,
                    onChargePressed: () => _openCheckout(),
                  )
                : null,
          ),
        );
      },
    );
  }
}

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
      color: Colors.white,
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
                      ? PosColors.primaryLight.withValues(alpha: 0.45)
                      : Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: inCart
                        ? PosColors.primary
                        : isMulti
                        ? PosColors.primary.withValues(alpha: 0.35)
                        : PosColors.border,
                    width: inCart ? 1.6 : 1,
                  ),
                  boxShadow: PosShadows.card,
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
                                    : Colors.white.withValues(alpha: 0.92),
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
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: PosColors.textPrimary,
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
    required this.onChargePressed,
  });

  final VoidCallback onTapCart;
  final VoidCallback onChargePressed;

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
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: PosColors.border)),
        boxShadow: [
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
            if (hasItems) ...[
              const SizedBox(width: 8),
              FilledButton.icon(
                key: const Key('mobile_quick_charge_button'),
                onPressed: onChargePressed,
                icon: const Icon(Icons.payments_outlined, size: 18),
                label: const Text('ငွေရှင်းမည်'),
                style: FilledButton.styleFrom(
                  backgroundColor: PosColors.primary,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
