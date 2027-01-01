// ignore_for_file: unused_element_parameter

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../l10n/app_language.dart';
import '../l10n/ui.dart';

import '../../domain/entities/barcode_label_entities.dart';
import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/product_entities.dart';
import '../../domain/entities/purchase_entities.dart';
import '../../domain/usecases/calculate_weighted_average_cost_usecase.dart';
import '../../domain/utils/phone_validator.dart';
import '../providers/auth_provider.dart';
import '../providers/catalog_provider.dart';
import '../providers/inventory_provider.dart';
import '../providers/purchase_provider.dart';
import '../providers/shift_provider.dart';
import '../theme/pos_theme.dart';
import '../utils/formatters.dart';
import 'barcode_label_print_dialog.dart';
import 'date_filter_bar.dart';
import 'pos_ui_kit.dart';
import 'price_review_dialog.dart';

part 'purchase/purchase_shared_widgets.dart';
part 'purchase/purchase_orders_section.dart';
part 'purchase/purchase_order_list_items.dart';
part 'purchase/suppliers_section.dart';
part 'purchase/supplier_detail_dialog.dart';
part 'purchase/create_purchase_order_dialog.dart';
part 'purchase/receive_purchase_order_dialog.dart';
part 'purchase/supplier_form_dialog.dart';
part 'purchase/record_supplier_payment_dialog.dart';
part 'purchase/purchase_picker_dialogs.dart';
