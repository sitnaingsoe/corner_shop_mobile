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
  });

  final String id;
  final String tenantId;
  final String planName;
  final LicenseStatus status;
  final DateTime? expiresAt;
  final int? maxCounters;
  final int? maxStaff;
  final DateTime? warningAt;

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
    };
  }

  factory ShopLicense.fromJson(Map<String, dynamic> json) {
    return ShopLicense(
      id: json['id'] as String? ?? '',
      tenantId: json['tenantId'] as String? ?? '',
      planName: json['planName'] as String? ?? '-',
      status: LicenseStatus.fromApi(json['status'] as String?),
      expiresAt: DateTime.tryParse(json['expiresAt'] as String? ?? ''),
      maxCounters: (json['maxCounters'] as num?)?.toInt(),
      maxStaff: (json['maxStaff'] as num?)?.toInt(),
      warningAt: DateTime.tryParse(json['warningAt'] as String? ?? ''),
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
