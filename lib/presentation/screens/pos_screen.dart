import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../l10n/app_language.dart';
import '../l10n/ui.dart';
import '../widgets/language_toggle.dart';

import '../../data/local/app_database.dart';
import '../../domain/entities/product_entities.dart';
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
  register('POS အရောင်း', Icons.point_of_sale_outlined),
  history('ပြေစာမှတ်တမ်း', Icons.receipt_long_outlined),
  inventory('ပစ္စည်း', Icons.inventory_2_outlined),
  suppliers('Supplier များ', Icons.local_shipping_outlined),
  purchaseOrders('အဝယ်အော်ဒါ (PO)', Icons.shopping_cart_checkout),
  accountsPayable('ပေးရန်ကျန်ငွေ (AP)', Icons.request_quote_outlined),
  reports('အစီရင်ခံစာ', Icons.analytics_outlined),
  credit('အကြွေးစာရင်း', Icons.account_balance_wallet_outlined),
  shift('ဆိုင်းနှင့် ငွေသားအံဆွဲ', Icons.savings_outlined);

  const _PosTab(this.label, this.icon);
  final String label;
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    Future.microtask(() {
      ref.read(printerNotifierProvider.notifier).loadConnected();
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

  Widget _drawerTabTile(_PosTab tab) {
    return _drawerTile(
      key: Key('drawer_tab_${tab.name}'),
      icon: tab.icon,
      title: tab.label,
      selected: _activeTab == tab,
      onTap: () {
        Navigator.of(context).pop();
        _selectTab(tab);
      },
    );
  }

  Widget _drawerSectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
      child: Text(
        text,
        style: const TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w700,
          color: PosColors.textMuted,
        ),
      ),
    );
  }

  Widget _drawerTile({
    Key? key,
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    bool selected = false,
    Color? iconColor,
    Color? titleColor,
  }) {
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
        leading: Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: selected
                ? PosColors.primary.withValues(alpha: 0.12)
                : PosColors.surfaceMuted,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(
            icon,
            size: 20,
            color: selected
                ? PosColors.primary
                : (iconColor ?? PosColors.textSecondary),
          ),
        ),
        title: Text(
          title,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 14,
            height: 1.3,
            fontWeight: selected ? FontWeight.w700 : FontWeight.w600,
            color: selected
                ? PosColors.primaryDark
                : (titleColor ?? PosColors.textPrimary),
          ),
        ),
        onTap: onTap,
      ),
    );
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
        final isCompactLandscape =
            isTabletLandscape && constraints.maxWidth < 1000;
        final showRegisterCartBar =
            !isTabletLandscape && _activeTab == _PosTab.register;

        return HidBarcodeListener(
          enabled: _activeTab == _PosTab.register,
          onBarcodeScanned: _handleScannedBarcode,
          child: Scaffold(
            drawer: isTabletLandscape
                ? null
                : Drawer(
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
                              children: [
                                _drawerSectionLabel(
                                  isEnglish ? 'Sales & Services' : 'အရောင်းနှင့် ဝန်ဆောင်မှု',
                                ),
                                _drawerTabTile(_PosTab.register),
                                _drawerTabTile(_PosTab.history),
                                _drawerTile(
                                  key: const Key('drawer_credit_ledger'),
                                  icon: Icons.account_balance_wallet_outlined,
                                  iconColor: PosColors.primary,
                                  title: creditSummary.indebted > 0
                                      ? (isEnglish
                                            ? 'Credit Ledger (${formatMmk(creditSummary.receivable)})'
                                            : 'အကြွေးစာရင်း (${formatMmk(creditSummary.receivable)})')
                                      : (isEnglish ? 'Credit Ledger' : 'အကြွေးစာရင်း'),
                                  onTap: () {
                                    Navigator.of(context).pop();
                                    _selectTab(_PosTab.credit);
                                  },
                                ),
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 10),
                                  child: Divider(),
                                ),
                                _drawerSectionLabel(
                                  isEnglish
                                      ? 'Inventory Management'
                                      : 'ကုန်ပစ္စည်း စီမံခန့်ခွဲမှု',
                                ),
                                _drawerTabTile(_PosTab.inventory),
                                _drawerTabTile(_PosTab.purchaseOrders),
                                _drawerTabTile(_PosTab.suppliers),
                                _drawerTabTile(_PosTab.accountsPayable),
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 10),
                                  child: Divider(),
                                ),
                                _drawerSectionLabel(
                                  isEnglish
                                      ? 'Finance & Reports'
                                      : 'ငွေစာရင်းနှင့် အစီရင်ခံစာ',
                                ),
                                _drawerTile(
                                  key: const Key('drawer_shift_drawer'),
                                  icon: hasOpenShift
                                      ? Icons.lock_open_outlined
                                      : Icons.point_of_sale_outlined,
                                  iconColor: hasOpenShift
                                      ? PosColors.success
                                      : PosColors.warning,
                                  title: hasOpenShift
                                      ? (isEnglish
                                            ? 'Shift & Cash Drawer (Open)'
                                            : 'ဆိုင်းနှင့် ငွေသားအံဆွဲ (ဖွင့်ထား)')
                                      : (isEnglish
                                            ? 'Open Shift (Opening Cash)'
                                            : 'ဆိုင်ဖွင့်ရန် (Opening Cash)'),
                                  onTap: () {
                                    Navigator.of(context).pop();
                                    _selectTab(_PosTab.shift);
                                  },
                                ),
                                _drawerTabTile(_PosTab.reports),
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 10),
                                  child: Divider(),
                                ),
                                _drawerSectionLabel(
                                  isEnglish ? 'System Settings' : 'စနစ် ဆက်တင်',
                                ),
                                _drawerTile(
                                  key: const Key('drawer_switch_staff_pin'),
                                  icon: Icons.pin_outlined,
                                  title: isEnglish
                                      ? 'Switch staff by PIN'
                                      : 'PIN ဖြင့် ဝန်ထမ်းပြောင်းမည်',
                                  onTap: () {
                                    Navigator.of(context).pop();
                                    showStaffPinSwitchDialog(context);
                                  },
                                ),
                                if (showSync)
                                  _drawerTile(
                                    key: const Key('drawer_sync_status'),
                                    icon: salesSummary.needsAttentionCount > 0
                                        ? Icons.error_outline
                                        : salesSummary.pendingSyncCount > 0
                                        ? Icons.cloud_upload_outlined
                                        : Icons.cloud_done_outlined,
                                    iconColor: syncHealthColor(
                                      salesSummary.overallStatus,
                                    ),
                                    title:
                                        'Sync: ${salesSummary.overallStatus.label}'
                                        '${salesSummary.pendingSyncCount > 0 ? ' (${salesSummary.pendingSyncCount})' : ''}',
                                    onTap: () {
                                      Navigator.of(context).pop();
                                      showSyncStatusDialog(context);
                                    },
                                  ),
                                _drawerTile(
                                  key: const Key('drawer_language_toggle'),
                                  icon: Icons.translate_rounded,
                                  title: isEnglish
                                      ? 'Language: English'
                                      : 'ဘာသာစကား: မြန်မာ',
                                  onTap: () => ref
                                      .read(appLanguageProvider.notifier)
                                      .toggle(),
                                ),
                                _drawerTile(
                                  key: const Key('drawer_backup_restore'),
                                  icon: Icons.backup_outlined,
                                  title: 'Backup / Restore',
                                  onTap: () {
                                    Navigator.of(context).pop();
                                    showBackupRestoreDialog(context);
                                  },
                                ),
                                _drawerTile(
                                  icon: Icons.print_outlined,
                                  title: isEnglish ? 'Printer & Tax' : 'Printer နှင့် အခွန်',
                                  onTap: () {
                                    Navigator.of(context).pop();
                                    _openPrinterSettings();
                                  },
                                ),
                                const Padding(
                                  padding: EdgeInsets.symmetric(vertical: 10),
                                  child: Divider(),
                                ),
                                _drawerTile(
                                  icon: Icons.logout,
                                  iconColor: PosColors.danger,
                                  titleColor: PosColors.danger,
                                  title: 'အကောင့်မှ ထွက်မည်',
                                  onTap: () {
                                    Navigator.of(context).pop();
                                    authNotifier.logout();
                                  },
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
            appBar: AppBar(
              titleSpacing: isTabletLandscape ? 16 : 4,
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
                    key: const Key('credit_ledger_button'),
                    visualDensity: VisualDensity.compact,
                    tooltip:
                        'အကြွေးစာရင်း (${formatMmk(creditSummary.receivable)})',
                    onPressed: () => _selectTab(_PosTab.credit),
                    color: _activeTab == _PosTab.credit
                        ? PosColors.primary
                        : null,
                    icon: Badge(
                      isLabelVisible: creditSummary.indebted > 0,
                      backgroundColor: PosColors.danger,
                      label: Text('${creditSummary.indebted}'),
                      child: const Icon(Icons.account_balance_wallet_outlined),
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
                if (showSync)
                  const Padding(
                    padding: EdgeInsets.only(right: 4),
                    child: SyncStatusPill(compact: true),
                  ),
                if (isTabletLandscape) ...[
                  for (final tab in const [
                    _PosTab.register,
                    _PosTab.history,
                    _PosTab.inventory,
                    _PosTab.reports,
                  ])
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: isCompactLandscape
                          ? IconButton(
                              key: Key('nav_tab_${tab.name}'),
                              tooltip: tab.label,
                              visualDensity: VisualDensity.compact,
                              onPressed: () => _selectTab(tab),
                              color: _activeTab == tab
                                  ? PosColors.primary
                                  : null,
                              icon: Icon(tab.icon, size: 20),
                            )
                          : _activeTab == tab
                          ? FilledButton.tonalIcon(
                              key: Key('nav_tab_${tab.name}'),
                              onPressed: () => _selectTab(tab),
                              icon: Icon(tab.icon, size: 17),
                              label: Text(tab.label),
                              style: FilledButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                              ),
                            )
                          : TextButton.icon(
                              key: Key('nav_tab_${tab.name}'),
                              onPressed: () => _selectTab(tab),
                              icon: Icon(tab.icon, size: 17),
                              label: Text(tab.label),
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 8,
                                ),
                              ),
                            ),
                    ),
                ],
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
                    } else if (value == 'printer_tax') {
                      _openPrinterSettings();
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
                    if (session.role.canManageSuppliersAndPurchases) ...[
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
                      value: 'printer_tax',
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: Icon(Icons.print_outlined),
                        title: Text('Printer နှင့် အခွန်'),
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
                Expanded(
                  child: switch (_activeTab) {
                    _PosTab.register =>
                      isTabletLandscape
                          ? _TabletSplitRegisterLayout(
                              searchController: _searchController,
                              onScanPressed: _openBarcodeScannerDialog,
                              onTapProduct: _onTapProduct,
                              onShowMessage: (msg) =>
                                  _showToast(msg, isError: true),
                              onChargePressed: () => _openCheckout(),
                            )
                          : _PhoneRegisterLayout(
                              searchController: _searchController,
                              onScanPressed: _openBarcodeScannerDialog,
                              onTapProduct: _onTapProduct,
                            ),
                    _PosTab.history => const SalesHistoryView(),
                    _PosTab.inventory => InventoryView(
                      initialSection: InventorySection.stock,
                      showSections: isTabletLandscape,
                    ),
                    _PosTab.suppliers => const SuppliersScreen(),
                    _PosTab.purchaseOrders => const PurchaseOrdersScreen(),
                    _PosTab.accountsPayable => const AccountsPayableScreen(),
                    _PosTab.reports => const ReportsView(),
                    _PosTab.credit => const CreditLedgerPage(),
                    _PosTab.shift => const ShiftHubView(),
                  },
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
    // Keep the cart usable on phone landscape too: shrink it a little when
    // the screen is narrow so the product grid keeps enough room.
    final screenWidth = MediaQuery.sizeOf(context).width;
    final cartWidth = (screenWidth * 0.42).clamp(300.0, 380.0).toDouble();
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
