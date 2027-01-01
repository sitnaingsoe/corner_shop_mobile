import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/printer_entities.dart';
import '../../domain/entities/product_entities.dart';
import '../../domain/entities/shop_entities.dart';

/// App settings storage (connection mode/URL, tax, printer).
/// Auth session and Platform Admin account/license are in `AuthLocalStore`.
class SessionPreferences {
  SessionPreferences({this.enabled = true});

  final bool enabled;

  static const _keyUseLive = 'cs_use_live_server';
  static const _keyBaseUrl = 'cs_base_url';
  static const _keyTaxMode = 'cs_tax_mode';
  static const _keyTaxRate = 'cs_tax_rate_percent';
  static const _keyPrinterId = 'cs_printer_id';
  static const _keyPrinterName = 'cs_printer_name';
  static const _keyPrinterAddress = 'cs_printer_address';
  static const _keyPrinterType = 'cs_printer_type';
  static const _keyPrinterPaperWidth = 'cs_printer_paper_width_mm';

  static const defaultBaseUrl = 'https://corner-shop-beta.vercel.app';

  ConnectionConfig _memoryConfig = const ConnectionConfig(
    useLiveServer: true,
    baseUrl: defaultBaseUrl,
  );
  PrinterDevice? _memoryPrinter;
  final Map<String, ReceiptShopProfile> _memoryReceiptProfiles = {};
  final Map<String, MmqrProfile> _memoryMmqrProfiles = {};
  final Map<String, List<String>> _memoryFavoriteProductIds = {};
  final Map<String, Map<String, PriceReviewItem>> _memoryPriceReviewItems = {};

  Future<ConnectionConfig> load() async {
    if (!enabled) return _memoryConfig;
    final prefs = await SharedPreferences.getInstance();
    return ConnectionConfig(
      useLiveServer: prefs.getBool(_keyUseLive) ?? true,
      baseUrl: prefs.getString(_keyBaseUrl) ?? defaultBaseUrl,
      taxMode: TaxMode.fromApi(prefs.getString(_keyTaxMode) ?? 'NONE'),
      taxRatePercent: prefs.getDouble(_keyTaxRate) ?? 0,
    );
  }

  Future<void> saveModeAndUrl({
    required bool useLiveServer,
    required String baseUrl,
  }) async {
    final normalized = baseUrl.trim().isEmpty ? defaultBaseUrl : baseUrl.trim();
    _memoryConfig = ConnectionConfig(
      useLiveServer: useLiveServer,
      baseUrl: normalized,
      taxMode: _memoryConfig.taxMode,
      taxRatePercent: _memoryConfig.taxRatePercent,
    );
    if (!enabled) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyUseLive, useLiveServer);
    await prefs.setString(_keyBaseUrl, normalized);
  }

  Future<void> saveTaxSettings({
    required TaxMode taxMode,
    required double taxRatePercent,
  }) async {
    _memoryConfig = ConnectionConfig(
      useLiveServer: _memoryConfig.useLiveServer,
      baseUrl: _memoryConfig.baseUrl,
      taxMode: taxMode,
      taxRatePercent: taxRatePercent,
    );
    if (!enabled) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyTaxMode, taxMode.apiValue);
    await prefs.setDouble(_keyTaxRate, taxRatePercent);
  }

  /// Loads the saved receipt header/footer profile for [tenantId].
  /// Returns null when nothing has been saved yet.
  Future<ReceiptShopProfile?> loadReceiptProfile(String tenantId) async {
    if (!enabled) return _memoryReceiptProfiles[tenantId];
    final prefs = await SharedPreferences.getInstance();
    final address = prefs.getString('cs_receipt_address_$tenantId');
    final phone = prefs.getString('cs_receipt_phone_$tenantId');
    final footer = prefs.getString('cs_receipt_footer_$tenantId');
    if (address == null && phone == null && footer == null) return null;
    return ReceiptShopProfile(
      address: address ?? '',
      phone: phone ?? '',
      footerText: footer ?? ReceiptShopProfile.defaultFooterText,
    );
  }

  Future<void> saveReceiptProfile(
    String tenantId,
    ReceiptShopProfile profile,
  ) async {
    _memoryReceiptProfiles[tenantId] = profile;
    if (!enabled) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('cs_receipt_address_$tenantId', profile.address.trim());
    await prefs.setString('cs_receipt_phone_$tenantId', profile.phone.trim());
    await prefs.setString(
      'cs_receipt_footer_$tenantId',
      profile.footerText.trim(),
    );
  }

  Future<MmqrProfile?> loadMmqrProfile(String tenantId) async {
    if (!enabled) return _memoryMmqrProfiles[tenantId];
    final prefs = await SharedPreferences.getInstance();
    final payload = prefs.getString('cs_mmqr_payload_$tenantId');
    final merchantName = prefs.getString('cs_mmqr_merchant_$tenantId');
    if (payload == null || payload.trim().isEmpty) return null;
    return MmqrProfile(
      basePayload: payload.trim(),
      merchantName: merchantName?.trim() ?? '',
    );
  }

  Future<void> saveMmqrProfile(String tenantId, MmqrProfile profile) async {
    final trimmed = profile.basePayload.trim();
    if (trimmed.isEmpty) {
      _memoryMmqrProfiles.remove(tenantId);
    } else {
      _memoryMmqrProfiles[tenantId] = MmqrProfile(
        basePayload: trimmed,
        merchantName: profile.merchantName.trim(),
      );
    }
    if (!enabled) return;
    final prefs = await SharedPreferences.getInstance();
    if (trimmed.isEmpty) {
      await prefs.remove('cs_mmqr_payload_$tenantId');
      await prefs.remove('cs_mmqr_merchant_$tenantId');
      return;
    }
    await prefs.setString('cs_mmqr_payload_$tenantId', trimmed);
    await prefs.setString(
      'cs_mmqr_merchant_$tenantId',
      profile.merchantName.trim(),
    );
  }

  Future<PrinterDevice?> loadSavedPrinter() async {
    if (!enabled) return _memoryPrinter;
    final prefs = await SharedPreferences.getInstance();
    final id = prefs.getString(_keyPrinterId);
    final name = prefs.getString(_keyPrinterName);
    final address = prefs.getString(_keyPrinterAddress);
    final typeRaw = prefs.getString(_keyPrinterType);
    if (id == null || name == null || address == null || typeRaw == null) {
      return null;
    }
    return PrinterDevice(
      id: id,
      name: name,
      address: address,
      connectionType: PrinterConnectionType.fromApi(typeRaw),
      paperWidthMm: prefs.getInt(_keyPrinterPaperWidth) ?? 58,
    );
  }

  Future<void> savePrinter(PrinterDevice? device) async {
    _memoryPrinter = device;
    if (!enabled) return;
    final prefs = await SharedPreferences.getInstance();
    if (device == null) {
      await prefs.remove(_keyPrinterId);
      await prefs.remove(_keyPrinterName);
      await prefs.remove(_keyPrinterAddress);
      await prefs.remove(_keyPrinterType);
      await prefs.remove(_keyPrinterPaperWidth);
      return;
    }
    await prefs.setString(_keyPrinterId, device.id);
    await prefs.setString(_keyPrinterName, device.name);
    await prefs.setString(_keyPrinterAddress, device.address);
    await prefs.setString(_keyPrinterType, device.connectionType.apiValue);
    await prefs.setInt(_keyPrinterPaperWidth, device.paperWidthMm);
  }

  /// Loads pinned quick-sell / favorite product IDs for [tenantId].
  Future<List<String>> loadFavoriteProductIds(String tenantId) async {
    if (!enabled) {
      return List<String>.from(_memoryFavoriteProductIds[tenantId] ?? const []);
    }
    final prefs = await SharedPreferences.getInstance();
    return List<String>.from(
      prefs.getStringList('cs_favorite_products_$tenantId') ?? const [],
    );
  }

  Future<void> saveFavoriteProductIds(
    String tenantId,
    List<String> productIds,
  ) async {
    final cleaned = productIds
        .map((id) => id.trim())
        .where((id) => id.isNotEmpty)
        .toSet()
        .toList();
    _memoryFavoriteProductIds[tenantId] = cleaned;
    if (!enabled) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList('cs_favorite_products_$tenantId', cleaned);
  }

  /// Loads products flagged for selling-price review after a cost price change.
  Future<Map<String, PriceReviewItem>> loadPriceReviewItems(
    String tenantId,
  ) async {
    if (!enabled) {
      return Map<String, PriceReviewItem>.from(
        _memoryPriceReviewItems[tenantId] ?? const {},
      );
    }
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString('cs_price_review_items_$tenantId');
    if (raw == null || raw.trim().isEmpty) return const {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const {};
      final result = <String, PriceReviewItem>{};
      for (final item in decoded) {
        if (item is Map<String, dynamic>) {
          final parsed = PriceReviewItem.fromJson(item);
          if (parsed.productId.isNotEmpty) {
            result[parsed.productId] = parsed;
          }
        }
      }
      return result;
    } catch (_) {
      return const {};
    }
  }

  Future<void> savePriceReviewItems(
    String tenantId,
    Map<String, PriceReviewItem> items,
  ) async {
    _memoryPriceReviewItems[tenantId] = Map<String, PriceReviewItem>.from(items);
    if (!enabled) return;
    final prefs = await SharedPreferences.getInstance();
    if (items.isEmpty) {
      await prefs.remove('cs_price_review_items_$tenantId');
      return;
    }
    final encoded = jsonEncode(items.values.map((e) => e.toJson()).toList());
    await prefs.setString('cs_price_review_items_$tenantId', encoded);
  }
}
