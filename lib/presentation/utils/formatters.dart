import 'package:material_ui/material_ui.dart';

import '../../domain/entities/pos_enums.dart';

String formatMmk(int amount) {
  final isNegative = amount < 0;
  final digits = amount.abs().toString();
  final buffer = StringBuffer();

  for (var i = 0; i < digits.length; i++) {
    final remaining = digits.length - i;
    buffer.write(digits[i]);
    if (remaining > 1 && remaining % 3 == 1) {
      buffer.write(',');
    }
  }

  final formatted = '${buffer.toString()} ကျပ်';
  return isNegative ? '-$formatted' : formatted;
}

String formatQty(double qty) {
  if (qty == qty.roundToDouble()) {
    return qty.toInt().toString();
  }
  return qty.toStringAsFixed(2);
}

String formatDateTime(DateTime dt) {
  final y = dt.year.toString().padLeft(4, '0');
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  return '$y-$m-$d $hh:$mm';
}

IconData iconForPaymentMethod(PaymentMethod method) {
  return switch (method) {
    PaymentMethod.cash => Icons.payments_outlined,
    PaymentMethod.mobileWallet => Icons.qr_code_2,
    PaymentMethod.card => Icons.credit_card_outlined,
    PaymentMethod.bankTransfer => Icons.account_balance_outlined,
    PaymentMethod.credit => Icons.receipt_long_outlined,
  };
}

(Color, IconData) visualForProductKey(String key) {
  return switch (key) {
    'beverages_red' => (const Color(0xFFDC2626), Icons.local_drink_outlined),
    'beverages_blue' => (const Color(0xFF0284C7), Icons.water_drop_outlined),
    'beverages_brown' => (const Color(0xFF92400E), Icons.coffee_outlined),
    'beverages_amber' => (const Color(0xFFD97706), Icons.bolt_outlined),
    'snacks_gold' => (const Color(0xFFCA8A04), Icons.fastfood_outlined),
    'snacks_orange' => (const Color(0xFFEA580C), Icons.ramen_dining_outlined),
    'snacks_indigo' => (const Color(0xFF4F46E5), Icons.cookie_outlined),
    'snacks_teal' => (const Color(0xFF0F766E), Icons.eco_outlined),
    'dairy_blue' => (const Color(0xFF2563EB), Icons.breakfast_dining_outlined),
    'dairy_brown' => (const Color(0xFFB45309), Icons.bakery_dining_outlined),
    'household_lime' => (
      const Color(0xFF16A34A),
      Icons.cleaning_services_outlined,
    ),
    'household_cyan' => (const Color(0xFF0D9488), Icons.layers_outlined),
    'household_purple' => (
      const Color(0xFF7C3AED),
      Icons.local_laundry_service_outlined,
    ),
    'personal_red' => (const Color(0xFF059669), Icons.clean_hands_outlined),
    _ => (const Color(0xFF0F766E), Icons.inventory_2_outlined),
  };
}
