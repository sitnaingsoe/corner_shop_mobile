import 'pos_enums.dart';

/// License status assigned by Platform Admin.
enum LicenseStatus {
  active('ACTIVE', 'အသုံးပြုနိုင်ပါသည်'),
  trial('TRIAL', 'စမ်းသုံးကာလ'),
  expired('EXPIRED', 'သက်တမ်းကုန်ဆုံးနေပါသည်'),
  suspended('SUSPENDED', 'ယာယီပိတ်ထားပါသည်'),
  unknown('UNKNOWN', 'အခြေအနေ မသိ');

  const LicenseStatus(this.apiValue, this.label);

  final String apiValue;
  final String label;

  bool get isUsable => this == active || this == trial;

  static LicenseStatus fromApi(String? raw) {
    final normalized = (raw ?? '').trim().toUpperCase();
    for (final value in values) {
      if (value.apiValue == normalized) return value;
    }
    return unknown;
  }
}

/// Result of the local + server account validity check.
enum AccountAccessStatus {
  unknown('အကောင့် အခြေအနေ မစစ်ဆေးရသေးပါ'),
  active('အကောင့် အသုံးပြုနိုင်ပါသည်'),
  blocked('အကောင့်ကို ပိတ်ထားပါသည်'),
  graceExpired('အော့ဖ်လိုင်း ခွင့်ပြုကာလ ကျော်လွန်နေပါသည်');

  const AccountAccessStatus(this.label);

  final String label;

  bool get canMakeSale => this == active;
}

/// Business vertical assigned to a shop by Platform Admin (or previewed in demo).
enum StoreBusinessType {
  general('GENERAL', 'ကုန်စုံ / အထွေထွေဆိုင်', 'General / Corner Shop'),
  electrical('ELECTRICAL', 'လျှပ်စစ်ပစ္စည်းဆိုင်', 'Electrical Equipment Store'),
  cabinet('CABINET', 'ဗီရို / ပရိဘောဂဆိုင်', 'Cabinet & Furniture Store');

  const StoreBusinessType(this.apiValue, this.label, this.englishLabel);

  final String apiValue;
  final String label;
  final String englishLabel;

  /// Label for the 2nd variant attribute (Size / Rating / Dimensions).
  String sizeAttributeLabel({bool english = false}) {
    switch (this) {
      case StoreBusinessType.general:
        return english ? 'Size' : 'အရွယ်အစား';
      case StoreBusinessType.electrical:
        return english ? 'Size / Rating' : 'အရွယ် / Rating';
      case StoreBusinessType.cabinet:
        return english ? 'Dimensions (W×H×D)' : 'အတိုင်းအတာ (W×H×D)';
    }
  }

  /// Label for the 3rd variant attribute (Flavor / Spec / Material).
  String thirdAttributeLabel({bool english = false}) {
    switch (this) {
      case StoreBusinessType.general:
        return english ? 'Flavor' : 'အရသာ';
      case StoreBusinessType.electrical:
        return english ? 'Spec (Watt/Amp)' : 'Spec (Watt/Amp)';
      case StoreBusinessType.cabinet:
        return english ? 'Material / Finish' : 'သားအမျိုးအစား';
    }
  }

  /// Recommended base & packaging unit presets for this business type.
  List<String> get unitPresets {
    switch (this) {
      case StoreBusinessType.general:
        return const [
          'ခု',
          'ထုပ်',
          'ဗူး',
          'ပုလင်း',
          'ဒါဇင်',
          'ကဒ်',
          'ဖာ',
          'kg',
          'g',
          'L',
        ];
      case StoreBusinessType.electrical:
        return const [
          'ခု',
          'မီတာ (m)',
          'ပေ (ft)',
          'ခွေ (Roll)',
          'စုံ (Set)',
          'ချောင်း',
          'ဘူး',
          'ဖာ',
        ];
      case StoreBusinessType.cabinet:
        return const ['လုံး', 'စုံ (Set)', 'ချပ်', 'ပေ (ft)', 'မီတာ (m)', 'ခု'];
    }
  }

  static StoreBusinessType fromApi(String? raw) {
    final normalized = (raw ?? '').trim().toUpperCase();
    for (final value in values) {
      if (value.apiValue == normalized) return value;
    }
    return general;
  }
}

/// Feature toggles controlled by Platform Admin per tenant/plan.
class ShopFeatureFlags {
  const ShopFeatureFlags({
    required this.warranty,
    required this.decimalQty,
    required this.dimensions,
    required this.depositDelivery,
    required this.quotation,
    required this.priceOverride,
  });

  final bool warranty;
  final bool decimalQty;
  final bool dimensions;
  final bool depositDelivery;
  final bool quotation;
  final bool priceOverride;

  factory ShopFeatureFlags.defaultsFor(StoreBusinessType type) {
    switch (type) {
      case StoreBusinessType.general:
        return const ShopFeatureFlags(
          warranty: false,
          decimalQty: false,
          dimensions: false,
          depositDelivery: false,
          quotation: false,
          priceOverride: false,
        );
      case StoreBusinessType.electrical:
        return const ShopFeatureFlags(
          warranty: true,
          decimalQty: true,
          dimensions: false,
          depositDelivery: false,
          quotation: true,
          priceOverride: true,
        );
      case StoreBusinessType.cabinet:
        return const ShopFeatureFlags(
          warranty: true,
          decimalQty: false,
          dimensions: true,
          depositDelivery: true,
          quotation: true,
          priceOverride: true,
        );
    }
  }

  Map<String, dynamic> toJson() => {
    'warranty': warranty,
    'decimalQty': decimalQty,
    'dimensions': dimensions,
    'depositDelivery': depositDelivery,
    'quotation': quotation,
    'priceOverride': priceOverride,
  };

  factory ShopFeatureFlags.fromJson(
    Map<String, dynamic>? json, {
    required StoreBusinessType fallbackType,
  }) {
    final defaults = ShopFeatureFlags.defaultsFor(fallbackType);
    if (json == null) return defaults;
    bool readBool(String key, bool fallback) {
      final v = json[key];
      return v is bool ? v : fallback;
    }

    return ShopFeatureFlags(
      warranty: readBool('warranty', defaults.warranty),
      decimalQty: readBool('decimalQty', defaults.decimalQty),
      dimensions: readBool('dimensions', defaults.dimensions),
      depositDelivery: readBool('depositDelivery', defaults.depositDelivery),
      quotation: readBool('quotation', defaults.quotation),
      priceOverride: readBool('priceOverride', defaults.priceOverride),
    );
  }
}

/// Shop license issued and controlled by Platform Admin.
class ShopLicense {
  const ShopLicense({
    required this.id,
    required this.tenantId,
    required this.planName,
    required this.status,
    this.expiresAt,
    this.maxCounters,
    this.maxStaff,
    this.warningAt,
    this.businessType = StoreBusinessType.general,
    this.features,
  });

  final String id;
  final String tenantId;
  final String planName;
  final LicenseStatus status;
  final DateTime? expiresAt;
  final int? maxCounters;
  final int? maxStaff;
  final DateTime? warningAt;
  final StoreBusinessType businessType;
  final ShopFeatureFlags? features;

  ShopFeatureFlags get effectiveFeatures =>
      features ?? ShopFeatureFlags.defaultsFor(businessType);

  /// Offline access stays open for 7 days after the license expires.
  static const offlineGracePeriod = Duration(days: 7);

  bool isExpiredAt(DateTime now) =>
      expiresAt != null && expiresAt!.isBefore(now);

  bool isUsableAt(DateTime now) => status.isUsable && !isExpiredAt(now);

  DateTime? _offlineDeadline() {
    final expiry = expiresAt;
    if (expiry == null ||
        !(status.isUsable || status == LicenseStatus.expired)) {
      return null;
    }
    return expiry.add(offlineGracePeriod);
  }

  bool canUseOfflineAt(DateTime now) {
    final deadline = _offlineDeadline();
    return deadline != null && !now.isAfter(deadline);
  }

  String? noticeAt(DateTime now) {
    final expiry = expiresAt;
    final deadline = _offlineDeadline();
    if (expiry == null || deadline == null) return null;
    if (now.isAfter(expiry) && !now.isAfter(deadline)) {
      return 'License သက်တမ်းကုန်ဆုံးပါပြီ။ Offline ခွင့်ပြုချိန်သည် ${deadline.toLocal()} အထိ ဖြစ်ပါသည်။';
    }
    if (warningAt != null &&
        !now.isBefore(warningAt!) &&
        !now.isAfter(expiry)) {
      return 'License သက်တမ်း ${expiry.toLocal()} တွင် ကုန်ဆုံးမည်။ သက်တမ်းတိုးပေးပါ။';
    }
    return null;
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'tenantId': tenantId,
      'planName': planName,
      'status': status.apiValue,
      if (expiresAt != null) 'expiresAt': expiresAt!.toIso8601String(),
      if (maxCounters != null) 'maxCounters': maxCounters,
      if (maxStaff != null) 'maxStaff': maxStaff,
      if (warningAt != null) 'warningAt': warningAt!.toIso8601String(),
      'businessType': businessType.apiValue,
      if (features != null) 'features': features!.toJson(),
    };
  }

  factory ShopLicense.fromJson(Map<String, dynamic> json) {
    final businessType = StoreBusinessType.fromApi(
      json['businessType'] as String?,
    );
    final rawFeatures = json['features'];
    final features = rawFeatures is Map<String, dynamic>
        ? ShopFeatureFlags.fromJson(rawFeatures, fallbackType: businessType)
        : null;
    return ShopLicense(
      id: json['id'] as String? ?? '',
      tenantId: json['tenantId'] as String? ?? '',
      planName: json['planName'] as String? ?? '-',
      status: LicenseStatus.fromApi(json['status'] as String?),
      expiresAt: DateTime.tryParse(json['expiresAt'] as String? ?? ''),
      maxCounters: (json['maxCounters'] as num?)?.toInt(),
      maxStaff: (json['maxStaff'] as num?)?.toInt(),
      warningAt: DateTime.tryParse(json['warningAt'] as String? ?? ''),
      businessType: businessType,
      features: features,
    );
  }
}

/// Account record controlled by Platform Admin.
class PlatformAccount {
  const PlatformAccount({
    required this.userId,
    required this.email,
    required this.fullName,
    required this.role,
    this.isActive = true,
  });

  final String userId;
  final String email;
  final String fullName;
  final UserRole role;
  final bool isActive;

  Map<String, dynamic> toJson() {
    return {
      'userId': userId,
      'email': email,
      'fullName': fullName,
      'role': role.apiValue,
      'isActive': isActive,
    };
  }

  factory PlatformAccount.fromJson(Map<String, dynamic> json) {
    return PlatformAccount(
      userId: json['userId'] as String? ?? '',
      email: json['email'] as String? ?? '',
      fullName: json['fullName'] as String? ?? '',
      role: UserRole.fromApi(json['role'] as String? ?? 'CASHIER'),
      isActive: json['isActive'] as bool? ?? true,
    );
  }
}
