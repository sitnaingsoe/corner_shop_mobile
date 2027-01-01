import 'pos_enums.dart';

class ProductVariantInfo {
  const ProductVariantInfo({
    this.groupId,
    this.groupName,
    this.color,
    this.size,
    this.flavor,
  });

  final String? groupId;
  final String? groupName;
  final String? color;
  final String? size;
  final String? flavor;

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
}

class ProductUnit {
  const ProductUnit({
    required this.id,
    required this.unitName,
    required this.conversionToBase,
    required this.isBase,
    required this.retailPrice,
    required this.wholesalePrice,
  });

  final String id;
  final String unitName;
  final double conversionToBase;
  final bool isBase;
  final int retailPrice;
  final int wholesalePrice;

  int priceFor(PriceTier tier) {
    return tier == PriceTier.wholesale ? wholesalePrice : retailPrice;
  }
}

class Product {
  const Product({
    required this.id,
    required this.sku,
    required this.name,
    required this.categoryId,
    required this.baseUnitName,
    required this.barcodes,
    required this.stockOnHand,
    required this.units,
    this.costPrice = 0,
    this.lowStockThreshold = 10.0,
    this.visualKey = 'default',
    this.photoBase64,
    this.trackInventory = true,
    this.variant,
    this.archivedAt,
    this.brand,
    this.warrantyMonths = 0,
    this.dimensions,
  });

  final String id;
  final String sku;
  final String name;
  final String? categoryId;
  final String baseUnitName;
  final List<String> barcodes;
  final double stockOnHand;
  final int costPrice;
  final double lowStockThreshold;
  final List<ProductUnit> units;
  final String visualKey;
  final String? photoBase64;
  final bool trackInventory;
  final ProductVariantInfo? variant;
  final String? brand;

  /// Optional warranty duration in months (e.g. 6, 12, 24 for electrical/cabinet).
  final int warrantyMonths;

  /// Optional dimensions or spec note (e.g. "4x6x2 ft" for cabinet/furniture).
  final String? dimensions;

  /// Set when the product is archived. Archived products are hidden from POS
  /// search and sale screens but keep their sales history.
  final DateTime? archivedAt;

  bool get isArchived => archivedAt != null;

  bool get isLowStock =>
      !isArchived && trackInventory && stockOnHand <= lowStockThreshold;
  bool get isOutOfStock =>
      !isArchived && trackInventory && stockOnHand <= 0;

  bool get isVariant =>
      variant != null &&
      ((variant!.groupId?.trim().isNotEmpty ?? false) ||
          variant!.hasAttributes);

  String get groupKey => (variant?.groupId?.trim().isNotEmpty ?? false)
      ? variant!.groupId!.trim()
      : id;

  String get displayGroupName =>
      (variant?.groupName?.trim().isNotEmpty ?? false)
      ? variant!.groupName!.trim()
      : name;

  String get variantLabel => variant?.summaryLabel ?? '';

  ProductUnit get defaultUnit {
    return units.firstWhere((u) => u.isBase, orElse: () => units.first);
  }

  List<ProductUnit> get secondaryUnits =>
      units.where((u) => !u.isBase && u.conversionToBase > 1).toList();

  ProductUnit? get preferredPurchaseUnit {
    ProductUnit? best;
    for (final u in units) {
      if (!u.isBase && u.conversionToBase > 1) {
        if (best == null || u.conversionToBase > best.conversionToBase) {
          best = u;
        }
      }
    }
    return best;
  }

  Product copyWith({
    double? stockOnHand,
    int? costPrice,
    double? lowStockThreshold,
    ProductVariantInfo? variant,
  }) {
    return Product(
      id: id,
      sku: sku,
      name: name,
      categoryId: categoryId,
      baseUnitName: baseUnitName,
      barcodes: barcodes,
      stockOnHand: stockOnHand ?? this.stockOnHand,
      costPrice: costPrice ?? this.costPrice,
      lowStockThreshold: lowStockThreshold ?? this.lowStockThreshold,
      units: units,
      visualKey: visualKey,
      photoBase64: photoBase64,
      trackInventory: trackInventory,
      variant: variant ?? this.variant,
      archivedAt: archivedAt,
      brand: brand,
      warrantyMonths: warrantyMonths,
      dimensions: dimensions,
    );
  }
}

class PackagingUnitInput {
  const PackagingUnitInput({
    this.id,
    required this.unitName,
    required this.conversionToBase,
    this.retailPrice,
    this.wholesalePrice,
  });

  final String? id;
  final String unitName;
  final double conversionToBase;
  final int? retailPrice;
  final int? wholesalePrice;
}

class UpdateProductInput {
  const UpdateProductInput({
    required this.productId,
    required this.name,
    required this.sku,
    required this.baseUnitName,
    required this.retailPrice,
    this.wholesalePrice,
    this.costPrice,
    this.categoryId,
    this.barcodes = const [],
    this.lowStockThreshold = 10,
    this.photoBase64,
    this.updatePhoto = false,
    this.extraUnits,
    this.brand,
    this.warrantyMonths,
    this.dimensions,
  });

  final String productId;
  final String name;
  final String sku;
  final String baseUnitName;
  final int retailPrice;
  final int? wholesalePrice;
  final int? costPrice;
  final String? categoryId;
  final List<String> barcodes;
  final double lowStockThreshold;
  final String? photoBase64;
  final bool updatePhoto;
  final List<PackagingUnitInput>? extraUnits;
  final String? brand;
  final int? warrantyMonths;
  final String? dimensions;
}

/// Tracks a product whose cost price recently changed so the owner is reminded
/// to review and update its selling price.
class PriceReviewItem {
  const PriceReviewItem({
    required this.productId,
    required this.previousCostPrice,
    required this.newCostPrice,
    required this.changedAt,
    this.poNumber,
  });

  final String productId;
  final int previousCostPrice;
  final int newCostPrice;
  final DateTime changedAt;
  final String? poNumber;

  int get costDiff => newCostPrice - previousCostPrice;
  bool get isIncrease => costDiff > 0;

  Map<String, dynamic> toJson() => {
    'productId': productId,
    'previousCostPrice': previousCostPrice,
    'newCostPrice': newCostPrice,
    'changedAt': changedAt.toIso8601String(),
    'poNumber': poNumber,
  };

  factory PriceReviewItem.fromJson(Map<String, dynamic> json) {
    return PriceReviewItem(
      productId: (json['productId'] as String? ?? '').trim(),
      previousCostPrice: (json['previousCostPrice'] as num?)?.round() ?? 0,
      newCostPrice: (json['newCostPrice'] as num?)?.round() ?? 0,
      changedAt:
          DateTime.tryParse(json['changedAt'] as String? ?? '') ??
          DateTime.now(),
      poNumber: json['poNumber'] as String?,
    );
  }
}
