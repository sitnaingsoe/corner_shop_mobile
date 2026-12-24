import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/shop_entities.dart';
import 'auth_provider.dart';
import 'di_providers.dart';

final receiptProfileProvider =
    NotifierProvider<ReceiptProfileNotifier, ReceiptShopProfile>(
      ReceiptProfileNotifier.new,
    );

/// Manages shop address, phone and receipt footer text on this device.
class ReceiptProfileNotifier extends Notifier<ReceiptShopProfile> {
  @override
  ReceiptShopProfile build() => const ReceiptShopProfile();

  Future<void> load(UserSession session) async {
    final prefs = ref.read(sessionPreferencesProvider);
    final saved = await prefs.loadReceiptProfile(session.shop.id);
    state = saved ?? ReceiptShopProfile.fromShop(session.shop);
  }

  Future<void> save(ReceiptShopProfile profile) async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null) return;
    final normalized = ReceiptShopProfile(
      address: profile.address.trim(),
      phone: profile.phone.trim(),
      footerText: profile.footerText.trim(),
    );
    await ref
        .read(sessionPreferencesProvider)
        .saveReceiptProfile(session.shop.id, normalized);
    state = normalized;
  }

  void reset() {
    state = const ReceiptShopProfile();
  }
}
