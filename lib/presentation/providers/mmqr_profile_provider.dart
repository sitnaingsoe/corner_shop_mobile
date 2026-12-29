import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/shop_entities.dart';
import '../../domain/utils/emvco_mmqr_builder.dart';
import 'auth_provider.dart';
import 'di_providers.dart';

final mmqrProfileProvider = NotifierProvider<MmqrProfileNotifier, MmqrProfile>(
  MmqrProfileNotifier.new,
);

/// Manages the shop's static MMQR / KBZPay QR payload on this device.
class MmqrProfileNotifier extends Notifier<MmqrProfile> {
  @override
  MmqrProfile build() => const MmqrProfile();

  Future<void> load(UserSession session) async {
    final prefs = ref.read(sessionPreferencesProvider);
    final saved = await prefs.loadMmqrProfile(session.shop.id);
    state = saved ?? const MmqrProfile();
  }

  /// Validates and saves [rawPayload]. Supports both EMVCo / MMQR payloads
  /// (dynamic amount injection) and static wallet QRs such as KBZPay Personal
  /// Receive Money QR. Returns an error message on invalid QR.
  Future<String?> savePayload(String rawPayload, {String? customName}) async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null) return 'အကောင့်ဝင်ရောက်ရန် လိုအပ်ပါသည်။';

    final trimmed = rawPayload.trim();
    if (trimmed.isEmpty) {
      await clear();
      return null;
    }

    final payloadType = EmvcoMmqrBuilder.classifyPayload(trimmed);
    if (payloadType == MmqrPayloadType.invalidEmvco) {
      return 'MMQR / EMVCo QR ပုံစံ မမှန်ကန်ပါ (CRC-16 စစ်ဆေးချက် မအောင်မြင်ပါ)။';
    }
    if (payloadType == MmqrPayloadType.invalid) {
      return 'QR string မမှန်ကန်ပါ။ ကျေးဇူးပြု၍ QR ကို ပြန်ဖတ်ပါ သို့မဟုတ် အပြည့်အစုံ ထည့်ပါ။';
    }

    final detectedName = EmvcoMmqrBuilder.extractMerchantName(trimmed) ?? '';
    final profile = MmqrProfile(
      basePayload: trimmed,
      merchantName: (customName?.trim().isNotEmpty ?? false)
          ? customName!.trim()
          : detectedName,
    );
    await ref
        .read(sessionPreferencesProvider)
        .saveMmqrProfile(session.shop.id, profile);
    state = profile;
    return null;
  }

  Future<void> clear() async {
    final session = ref.read(authNotifierProvider).session;
    if (session != null) {
      await ref
          .read(sessionPreferencesProvider)
          .saveMmqrProfile(session.shop.id, const MmqrProfile());
    }
    state = const MmqrProfile();
  }

  void reset() {
    state = const MmqrProfile();
  }
}
