import 'pos_enums.dart';
import 'product_entities.dart';

class ShopInfo {
  const ShopInfo({
    required this.id,
    required this.name,
    required this.slug,
    required this.currencyCode,
    this.phone,
    this.address,
  });

  final String id;
  final String name;
  final String slug;
  final String currencyCode;
  final String? phone;
  final String? address;
}

class CounterInfo {
  const CounterInfo({
    required this.id,
    required this.code,
    required this.name,
    this.phone,
    this.address,
    this.allowNegativeStock = false,
  });

  final String id;
  final String code;
  final String name;
  final String? phone;
  final String? address;
  final bool allowNegativeStock;
}

class UserSession {
  const UserSession({
    required this.userId,
    required this.email,
    required this.fullName,
    required this.role,
    required this.token,
    required this.shop,
    required this.counter,
  });

  final String userId;
  final String email;
  final String fullName;
  final UserRole role;
  final String token;
  final ShopInfo shop;
  final CounterInfo counter;
}

class StaffMember {
  const StaffMember({
    required this.userId,
    required this.email,
    required this.fullName,
    required this.role,
    required this.pin,
    this.token = '',
    this.pinHash = '',
    this.pinVersion = '',
  });

  final String userId;
  final String email;
  final String fullName;
  final UserRole role;
  final String pin;
  final String token;

  /// PIN hash sent by the server. Cached locally for offline PIN checks.
  final String pinHash;

  /// Server value that changes when the staff PIN changes. Empty when the
  /// server does not send one.
  final String pinVersion;
}

class ConnectionConfig {
  const ConnectionConfig({
    required this.useLiveServer,
    required this.baseUrl,
    this.taxMode = TaxMode.none,
    this.taxRatePercent = 0,
  });

  final bool useLiveServer;
  final String baseUrl;
  final TaxMode taxMode;
  final double taxRatePercent;
}

class PriceListInfo {
  const PriceListInfo({
    required this.id,
    required this.name,
    required this.priceType,
    required this.isDefault,
  });

  final String id;
  final String name;
  final PriceTier priceType;
  final bool isDefault;
}

/// Shop details printed on the receipt header and footer.
/// Stored on this device per shop account.
class ReceiptShopProfile {
  const ReceiptShopProfile({
    this.address = '',
    this.phone = '',
    this.footerText = defaultFooterText,
  });

  factory ReceiptShopProfile.fromShop(ShopInfo shop) {
    return ReceiptShopProfile(
      address: shop.address?.trim() ?? '',
      phone: shop.phone?.trim() ?? '',
    );
  }

  static const String defaultFooterText = 'ဝယ်ယူအားပေးမှုကို ကျေးဇူးတင်ပါသည်';

  final String address;
  final String phone;
  final String footerText;

  String get effectiveFooter => footerText.trim().isEmpty
      ? defaultFooterText
      : footerText.trim();

  ReceiptShopProfile copyWith({
    String? address,
    String? phone,
    String? footerText,
  }) {
    return ReceiptShopProfile(
      address: address ?? this.address,
      phone: phone ?? this.phone,
      footerText: footerText ?? this.footerText,
    );
  }
}

/// Static MMQR / KBZPay EMVCo QR payload saved on this device per shop so
/// checkout can generate offline dynamic amount-embedded QR codes.
class MmqrProfile {
  const MmqrProfile({this.basePayload = '', this.merchantName = ''});

  final String basePayload;
  final String merchantName;

  bool get isConfigured => basePayload.trim().isNotEmpty;

  MmqrProfile copyWith({String? basePayload, String? merchantName}) {
    return MmqrProfile(
      basePayload: basePayload ?? this.basePayload,
      merchantName: merchantName ?? this.merchantName,
    );
  }
}

class Category {
  const Category({required this.id, required this.name});

  final String id;
  final String name;
}

class Customer {
  const Customer({
    required this.id,
    required this.name,
    this.phone,
    this.creditBalance = 0,
    this.creditLimit = 0,
  });

  final String id;
  final String name;
  final String? phone;
  final int creditBalance;
  final int creditLimit;

  int get availableCredit =>
      creditLimit > 0 ? (creditLimit - creditBalance).clamp(0, creditLimit) : 0;

  Customer copyWith({
    String? name,
    String? phone,
    int? creditBalance,
    int? creditLimit,
  }) {
    return Customer(
      id: id,
      name: name ?? this.name,
      phone: phone ?? this.phone,
      creditBalance: creditBalance ?? this.creditBalance,
      creditLimit: creditLimit ?? this.creditLimit,
    );
  }
}

class ProductVariantDraft {
  const ProductVariantDraft({
    this.sku = '',
    this.barcode,
    this.color,
    this.size,
    this.flavor,
    required this.retailPrice,
    this.wholesalePrice,
    this.costPrice = 0,
    this.initialStock = 0,
    this.extraUnits,
  });

  final String sku;
  final String? barcode;
  final String? color;
  final String? size;
  final String? flavor;
  final int retailPrice;
  final int? wholesalePrice;
  final int costPrice;
  final double initialStock;
  final List<PackagingUnitInput>? extraUnits;

  bool get hasAttributes =>
      (color?.trim().isNotEmpty ?? false) ||
      (size?.trim().isNotEmpty ?? false) ||
      (flavor?.trim().isNotEmpty ?? false);

  String get summaryLabel {
    final parts = <String>[
      if (color != null && color!.trim().isNotEmpty) color!.trim(),
      if (size != null && size!.trim().isNotEmpty) size!.trim(),
      if (flavor != null && flavor!.trim().isNotEmpty) flavor!.trim(),
    ];
    return parts.join(' • ');
  }

  ProductVariantDraft copyWith({String? sku}) {
    return ProductVariantDraft(
      sku: sku ?? this.sku,
      barcode: barcode,
      color: color,
      size: size,
      flavor: flavor,
      retailPrice: retailPrice,
      wholesalePrice: wholesalePrice,
      costPrice: costPrice,
      initialStock: initialStock,
      extraUnits: extraUnits,
    );
  }
}

class CreateProductInput {
  const CreateProductInput({
    this.sku = '',
    required this.name,
    required this.baseUnitName,
    required this.retailPrice,
    this.wholesalePrice,
    this.costPrice = 0,
    this.categoryId,
    this.barcode,
    this.photoBase64,
    this.initialStock = 0,
    this.lowStockThreshold = 5,
    this.variantGroupId,
    this.variantGroupName,
    this.variantColor,
    this.variantSize,
    this.variantFlavor,
    this.variants = const [],
    this.extraUnits = const [],
    this.brand,
    this.warrantyMonths = 0,
    this.dimensions,
  });

  final String sku;
  final String name;
  final String baseUnitName;
  final int retailPrice;
  final int? wholesalePrice;
  final int costPrice;
  final String? categoryId;
  final String? barcode;
  final String? photoBase64;
  final double initialStock;
  final double lowStockThreshold;
  final String? variantGroupId;
  final String? variantGroupName;
  final String? variantColor;
  final String? variantSize;
  final String? variantFlavor;
  final List<ProductVariantDraft> variants;
  final List<PackagingUnitInput> extraUnits;
  final String? brand;
  final int warrantyMonths;
  final String? dimensions;

  bool get hasVariantList => variants.isNotEmpty;

  CreateProductInput copyWith({
    String? sku,
    List<ProductVariantDraft>? variants,
    List<PackagingUnitInput>? extraUnits,
  }) {
    return CreateProductInput(
      sku: sku ?? this.sku,
      name: name,
      baseUnitName: baseUnitName,
      retailPrice: retailPrice,
      wholesalePrice: wholesalePrice,
      costPrice: costPrice,
      categoryId: categoryId,
      barcode: barcode,
      photoBase64: photoBase64,
      initialStock: initialStock,
      lowStockThreshold: lowStockThreshold,
      variantGroupId: variantGroupId,
      variantGroupName: variantGroupName,
      variantColor: variantColor,
      variantSize: variantSize,
      variantFlavor: variantFlavor,
      variants: variants ?? this.variants,
      extraUnits: extraUnits ?? this.extraUnits,
      brand: brand,
      warrantyMonths: warrantyMonths,
      dimensions: dimensions,
    );
  }
}
