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

  /// Default base unit when creating a new product in this store type.
  String get defaultBaseUnit {
    switch (this) {
      case StoreBusinessType.general:
      case StoreBusinessType.electrical:
        return 'ခု';
      case StoreBusinessType.cabinet:
        return 'လုံး';
    }
  }

  /// Default bulk/packaging unit name when adding a secondary unit.
  String get defaultPackagingUnitName {
    switch (this) {
      case StoreBusinessType.general:
        return 'ဖာ';
      case StoreBusinessType.electrical:
        return 'ခွေ (Roll)';
      case StoreBusinessType.cabinet:
        return 'စုံ (Set)';
    }
  }

  /// Default conversion multiplier for a newly added bulk/packaging unit.
  String get defaultPackagingConversion {
    switch (this) {
      case StoreBusinessType.general:
        return '24';
      case StoreBusinessType.electrical:
        return '100';
      case StoreBusinessType.cabinet:
        return '2';
    }
  }

  /// Label for the 1st variant attribute (Color / Finish).
  String colorAttributeLabel({bool english = false}) {
    switch (this) {
      case StoreBusinessType.general:
      case StoreBusinessType.electrical:
        return english ? 'Color' : 'အရောင်';
      case StoreBusinessType.cabinet:
        return english ? 'Color / Finish' : 'အရောင် / Finish';
    }
  }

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

  /// Helpful hint when adding a custom base unit name.
  String baseUnitHint({bool english = false}) {
    switch (this) {
      case StoreBusinessType.general:
        return english
            ? 'Unit name (e.g. pcs, pack, box, bottle)'
            : 'ယူနစ်အမည် (ဥပမာ - ခု၊ ဘူး၊ ထုပ်၊ ပုလင်း)';
      case StoreBusinessType.electrical:
        return english
            ? 'Unit name (e.g. pcs, m, ft, Roll, Set, bar)'
            : 'ယူနစ်အမည် (ဥပမာ - ခု၊ မီတာ (m)၊ ပေ (ft)၊ ခွေ (Roll)၊ ချောင်း)';
      case StoreBusinessType.cabinet:
        return english
            ? 'Unit name (e.g. unit, Set, sheet, ft)'
            : 'ယူနစ်အမည် (ဥပမာ - လုံး၊ စုံ (Set)၊ ချပ်၊ ပေ (ft))';
    }
  }

  /// Section title for bulk/packaging units editor.
  String packagingSectionTitle({bool english = false}) {
    switch (this) {
      case StoreBusinessType.general:
        return english
            ? 'Carton / Bulk Purchase Units'
            : 'ဖာ / ကတ် အဝယ်ယူနစ်များ';
      case StoreBusinessType.electrical:
        return english
            ? 'Roll / Coil / Box Bulk Units'
            : 'ခွေ (Roll) / ဘူး လက်ကားယူနစ်များ';
      case StoreBusinessType.cabinet:
        return english ? 'Set / Bundle Units' : 'စုံ (Set) / အတွဲ ယူနစ်များ';
    }
  }

  /// Section subtitle explaining bulk-to-base conversion for this store type.
  String packagingSectionSubtitle(
    String baseUnitName, {
    bool english = false,
  }) {
    switch (this) {
      case StoreBusinessType.general:
        return english
            ? 'Order by carton in PO & resell by "$baseUnitName" in POS (e.g. 1 Carton = 24 $baseUnitName)'
            : 'PO တွင် ဖာ/ကတ်ဖြင့် မှာယူပြီး POS တွင် "$baseUnitName" ဖြင့် ရောင်းရန် (ဥပမာ ၁ ဖာ = ၂၄ $baseUnitName)';
      case StoreBusinessType.electrical:
        return english
            ? 'Buy by Roll/Box & sell by "$baseUnitName" in POS (e.g. 1 Roll = 100 $baseUnitName)'
            : 'PO တွင် ခွေ (Roll)/ဘူးဖြင့် မှာယူပြီး POS တွင် "$baseUnitName" ဖြင့် ရောင်းရန် (ဥပမာ ၁ ခွေ = ၁၀၀ $baseUnitName)';
      case StoreBusinessType.cabinet:
        return english
            ? 'Sell or order as a Set and track stock in "$baseUnitName" (e.g. 1 Set = 2 $baseUnitName)'
            : 'စုံ (Set)/အတွဲဖြင့် ရောင်း/မှာယူပြီး "$baseUnitName" ဖြင့် Stock တွက်ရန် (ဥပမာ ၁ စုံ = ၂ $baseUnitName)';
    }
  }

  /// Button label for adding a bulk/packaging unit.
  String packagingAddButtonLabel({bool english = false}) {
    switch (this) {
      case StoreBusinessType.general:
        return english ? 'Add Carton' : 'ဖာ/ကတ် ထည့်';
      case StoreBusinessType.electrical:
        return english ? 'Add Roll / Box' : 'ခွေ/ဘူး ထည့်';
      case StoreBusinessType.cabinet:
        return english ? 'Add Set' : 'စုံ (Set) ထည့်';
    }
  }

  /// Short human-readable meaning shown next to a unit name in dropdowns.
  String unitDisplayLabel(String unitName, {bool english = false}) {
    final trimmed = unitName.trim();
    switch (this) {
      case StoreBusinessType.electrical:
        return switch (trimmed) {
          'မီတာ (m)' => english ? 'Meter (m) — cable length' : 'မီတာ (m) — အရှည်တိုင်း',
          'ပေ (ft)' => english ? 'Foot (ft) — cable/pipe' : 'ပေ (ft) — ကြိုး/ပိုက် အရှည်',
          'ခွေ (Roll)' => english ? 'Roll / Coil — full wire coil' : 'ခွေ (Roll) — ဝါယာကြိုးခွေ',
          'စုံ (Set)' => english ? 'Set — matched pair/kit' : 'စုံ (Set) — အတွဲလိုက်',
          'ချောင်း' => english ? 'Bar / Pipe / Tube' : 'ချောင်း — ပိုက်/မီးချောင်း',
          'ခု' => english ? 'Piece — single item' : 'ခု — တစ်ခုချင်း',
          'ဘူး' => english ? 'Box — pack of parts' : 'ဘူး — ပစ္စည်းဘူး',
          'ဖာ' => english ? 'Carton — bulk box' : 'ဖာ — ဖာလိုက်',
          _ => trimmed,
        };
      case StoreBusinessType.cabinet:
        return switch (trimmed) {
          'လုံး' => english ? 'Unit — single cabinet/piece' : 'လုံး — တစ်လုံးချင်း',
          'စုံ (Set)' => english ? 'Set — full furniture set' : 'စုံ (Set) — အတွဲလိုက်',
          'ချပ်' => english ? 'Sheet / Panel — board/door' : 'ချပ် — သစ်ပြား/တံခါးချပ်',
          'ပေ (ft)' => english ? 'Foot (ft) — custom size' : 'ပေ (ft) — အတိုင်းအတာ',
          'မီတာ (m)' => english ? 'Meter (m) — custom length' : 'မီတာ (m) — အရှည်တိုင်း',
          'ခု' => english ? 'Piece — hardware/accessory' : 'ခု — အစိတ်အပိုင်း/တစ်ခုချင်း',
          _ => trimmed,
        };
      case StoreBusinessType.general:
        return switch (trimmed) {
          'ခု' => english ? 'Piece — single item' : 'ခု — တစ်ခုချင်း',
          'ထုပ်' => english ? 'Pack — packet / bag' : 'ထုပ် — အထုပ်လိုက်',
          'ဗူး' => english ? 'Can / Tin — canned item' : 'ဗူး — ဗူးလိုက်',
          'ဘူး' => english ? 'Box / Can — boxed item' : 'ဘူး — ဘူးလိုက်',
          'ပုလင်း' => english ? 'Bottle — drink / liquid' : 'ပုလင်း — ပုလင်းလိုက်',
          'ဒါဇင်' => english ? 'Dozen — 12 pcs' : 'ဒါဇင် — ၁၂ ခု',
          'ကဒ်' => english ? 'Card / Pack — blister pack' : 'ကဒ် — ကဒ်လိုက်',
          'တွဲ' => english ? 'Bundle / Strip — connected pack' : 'တွဲ — အတွဲလိုက်',
          'ဖာ' => english ? 'Carton — bulk box' : 'ဖာ — ဖာလိုက်',
          'kg' => english ? 'Kilogram (kg) — weight' : 'kg — အလေးချိန် (ကီလို)',
          'g' => english ? 'Gram (g) — small weight' : 'g — အလေးချိန် (ဂရမ်)',
          'L' => english ? 'Liter (L) — liquid volume' : 'L — အရည်ပမာဏ (လီတာ)',
          'ပိဿာ' => english ? 'Viss (ပိဿာ) — weight' : 'ပိဿာ — အလေးချိန်',
          _ => trimmed,
        };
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
          'ဘူး',
          'ပုလင်း',
          'ဒါဇင်',
          'ကဒ်',
          'တွဲ',
          'ဖာ',
          'kg',
          'g',
          'L',
          'ပိဿာ',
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
