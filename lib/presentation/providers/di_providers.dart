import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/hardware/printer_driver.dart';
import '../../data/hardware/scan_feedback_service.dart';
import '../../data/local/app_database.dart';
import '../../data/local/auth_local_store.dart';
import '../../data/local/pos_local_datasource.dart';
import '../../data/local/session_preferences.dart';
import '../../data/remote/dio_auth_api_client.dart';
import '../../data/remote/dio_platform_account_api_client.dart';
import '../../data/remote/dio_pos_api_client.dart';
import '../../data/repositories/audit_repository_impl.dart';
import '../../data/repositories/auth_repository_impl.dart';
import '../../data/repositories/backup_repository_impl.dart';
import '../../data/repositories/catalog_repository_impl.dart';
import '../../data/repositories/credit_repository_impl.dart';
import '../../data/repositories/inventory_repository_impl.dart';
import '../../data/repositories/platform_account_repository_impl.dart';
import '../../data/repositories/printer_repository_impl.dart';
import '../../data/repositories/purchase_repository_impl.dart';
import '../../data/repositories/sales_repository_impl.dart';
import '../../data/repositories/settings_repository_impl.dart';
import '../../data/repositories/shift_repository_impl.dart';
import '../../domain/entities/printer_entities.dart';
import '../../domain/entities/shop_entities.dart';
import '../../domain/utils/pos_sync_policy.dart';
import '../../domain/repositories/audit_repository.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../domain/repositories/backup_repository.dart';
import '../../domain/repositories/catalog_repository.dart';
import '../../domain/repositories/credit_repository.dart';
import '../../domain/repositories/inventory_repository.dart';
import '../../domain/repositories/platform_account_repository.dart';
import '../../domain/repositories/printer_repository.dart';
import '../../domain/repositories/purchase_repository.dart';
import '../../domain/repositories/sales_repository.dart';
import '../../domain/repositories/settings_repository.dart';
import '../../domain/repositories/shift_repository.dart';
import '../../domain/usecases/adjust_inventory_usecase.dart';
import '../../domain/usecases/calculate_tax_usecase.dart';
import '../../domain/usecases/calculate_weighted_average_cost_usecase.dart';
import '../../domain/usecases/complete_sale_usecase.dart';
import '../../domain/usecases/create_product_usecase.dart';
import '../../domain/usecases/login_usecase.dart';
import '../../domain/usecases/manage_cart_usecase.dart';
import '../../domain/usecases/print_receipt_usecase.dart';
import '../printing/receipt_widget_capture.dart';

// ---------------------------------------------------------------------------
// Data Layer Providers
// ---------------------------------------------------------------------------

final enablePersistenceProvider = Provider<bool>((ref) => true);

/// Tenant (shop account) that is currently signed in on this device.
/// POS data is stored per tenant so accounts on one device stay separate.
final activeTenantIdProvider = NotifierProvider<ActiveTenantNotifier, String?>(
  ActiveTenantNotifier.new,
);

class ActiveTenantNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void setTenant(String? tenantId) {
    final next = (tenantId == null || tenantId.trim().isEmpty)
        ? null
        : tenantId.trim();
    if (state == next) return;
    state = next;
  }
}

/// Shop name of the signed-in account, used to verify legacy data ownership.
final activeShopNameProvider =
    NotifierProvider<ActiveShopNameNotifier, String?>(
      ActiveShopNameNotifier.new,
    );

class ActiveShopNameNotifier extends Notifier<String?> {
  @override
  String? build() => null;

  void setShopName(String? shopName) {
    final next = (shopName == null || shopName.trim().isEmpty)
        ? null
        : shopName.trim();
    if (state == next) return;
    state = next;
  }
}

final appDatabaseProvider = Provider<AppDatabase>((ref) {
  final tenantId = ref.watch(activeTenantIdProvider);
  final db = tenantId == null
      ? AppDatabase.persistent()
      : AppDatabase.forTenant(tenantId);
  ref.onDispose(db.close);
  return db;
});

final sessionPreferencesProvider = Provider<SessionPreferences>((ref) {
  return SessionPreferences(enabled: ref.watch(enablePersistenceProvider));
});

final posLocalDataSourceProvider = Provider<PosLocalDataSource>((ref) {
  return PosLocalDataSource(ref.watch(appDatabaseProvider));
});

final catalogLocalDataSourceProvider = Provider<CatalogLocalDataSource>(
  (ref) => ref.watch(posLocalDataSourceProvider),
);

final salesLocalDataSourceProvider = Provider<SalesLocalDataSource>(
  (ref) => ref.watch(posLocalDataSourceProvider),
);

final inventoryLocalDataSourceProvider = Provider<InventoryLocalDataSource>(
  (ref) => ref.watch(posLocalDataSourceProvider),
);

final auditLocalDataSourceProvider = Provider<AuditLocalDataSource>(
  (ref) => ref.watch(posLocalDataSourceProvider),
);

final shiftLocalDataSourceProvider = Provider<ShiftLocalDataSource>(
  (ref) => ref.watch(posLocalDataSourceProvider),
);

final creditLocalDataSourceProvider = Provider<CreditLocalDataSource>(
  (ref) => ref.watch(posLocalDataSourceProvider),
);

final purchaseLocalDataSourceProvider = Provider<PurchaseLocalDataSource>(
  (ref) => ref.watch(posLocalDataSourceProvider),
);

final authLocalStoreProvider = Provider<AuthLocalStore>((ref) {
  return AuthLocalStore(enabled: ref.watch(enablePersistenceProvider));
});

final dioPosApiClientProvider = Provider<DioPosApiClient>((ref) {
  return DioPosApiClient(baseUrl: SessionPreferences.defaultBaseUrl);
});

final dioAuthApiClientProvider = Provider<DioAuthApiClient>((ref) {
  return DioAuthApiClient(baseUrl: SessionPreferences.defaultBaseUrl);
});

final dioPlatformAccountApiClientProvider =
    Provider<DioPlatformAccountApiClient>((ref) {
      return DioPlatformAccountApiClient(
        baseUrl: SessionPreferences.defaultBaseUrl,
      );
    });

final bluetoothPrinterDriverProvider = Provider<HardwarePrinterDriver>((ref) {
  return MethodChannelPrinterDriver(
    connectionType: PrinterConnectionType.bluetooth,
  );
});

final usbPrinterDriverProvider = Provider<HardwarePrinterDriver>((ref) {
  return MethodChannelPrinterDriver(connectionType: PrinterConnectionType.usb);
});

// ---------------------------------------------------------------------------
// Repository Providers (Domain Interfaces -> Data Implementations)
// ---------------------------------------------------------------------------

final settingsRepositoryProvider = Provider<SettingsRepository>((ref) {
  return SettingsRepositoryImpl(
    preferences: ref.watch(sessionPreferencesProvider),
    posApiClient: ref.watch(dioPosApiClientProvider),
    authApiClient: ref.watch(dioAuthApiClientProvider),
    platformApiClient: ref.watch(dioPlatformAccountApiClientProvider),
  );
});

final platformAccountRepositoryProvider = Provider<PlatformAccountRepository>((
  ref,
) {
  return PlatformAccountRepositoryImpl(
    preferences: ref.watch(sessionPreferencesProvider),
    authStore: ref.watch(authLocalStoreProvider),
    apiClient: ref.watch(dioPlatformAccountApiClientProvider),
  );
});

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepositoryImpl(
    preferences: ref.watch(sessionPreferencesProvider),
    authStore: ref.watch(authLocalStoreProvider),
    apiClient: ref.watch(dioAuthApiClientProvider),
  );
});

final backupRepositoryProvider = Provider<BackupRepository>((ref) {
  return BackupRepositoryImpl(
    database: ref.watch(appDatabaseProvider),
    tenantId: ref.watch(activeTenantIdProvider),
    shopName: ref.watch(activeShopNameProvider),
  );
});

/// Whether live mode also sends POS data to the server.
/// Off by default: the server does auth and account/license checks only.
final serverPosSyncEnabledProvider = Provider<bool>(
  (_) => serverPosSyncEnabledDefault,
);

final catalogRepositoryProvider = Provider<CatalogRepository>((ref) {
  return CatalogRepositoryImpl(
    preferences: ref.watch(sessionPreferencesProvider),
    localDataSource: ref.watch(catalogLocalDataSourceProvider),
    apiClient: ref.watch(dioPosApiClientProvider),
    enableServerSync: ref.watch(serverPosSyncEnabledProvider),
  );
});

final salesRepositoryProvider = Provider<SalesRepository>((ref) {
  return SalesRepositoryImpl(
    preferences: ref.watch(sessionPreferencesProvider),
    localDataSource: ref.watch(salesLocalDataSourceProvider),
    apiClient: ref.watch(dioPosApiClientProvider),
    enableServerSync: ref.watch(serverPosSyncEnabledProvider),
  );
});

final inventoryRepositoryProvider = Provider<InventoryRepository>((ref) {
  return InventoryRepositoryImpl(
    preferences: ref.watch(sessionPreferencesProvider),
    localDataSource: ref.watch(inventoryLocalDataSourceProvider),
    apiClient: ref.watch(dioPosApiClientProvider),
    enableServerSync: ref.watch(serverPosSyncEnabledProvider),
  );
});

final printerRepositoryProvider = Provider<PrinterRepository>((ref) {
  return PrinterRepositoryImpl(
    preferences: ref.watch(sessionPreferencesProvider),
    bluetoothDriver: ref.watch(bluetoothPrinterDriverProvider),
    usbDriver: ref.watch(usbPrinterDriverProvider),
  );
});

final auditRepositoryProvider = Provider<AuditRepository>((ref) {
  return AuditRepositoryImpl(
    localDataSource: ref.watch(auditLocalDataSourceProvider),
  );
});

final shiftRepositoryProvider = Provider<ShiftRepository>((ref) {
  return ShiftRepositoryImpl(
    localDataSource: ref.watch(shiftLocalDataSourceProvider),
  );
});

final creditRepositoryProvider = Provider<CreditRepository>((ref) {
  return CreditRepositoryImpl(
    localDataSource: ref.watch(creditLocalDataSourceProvider),
  );
});

final purchaseRepositoryProvider = Provider<PurchaseRepository>((ref) {
  return PurchaseRepositoryImpl(
    localDataSource: ref.watch(purchaseLocalDataSourceProvider),
  );
});

// ---------------------------------------------------------------------------
// Domain UseCase Providers
// ---------------------------------------------------------------------------

final calculateTaxUseCaseProvider = Provider<CalculateTaxUseCase>(
  (_) => const CalculateTaxUseCase(),
);

final calculateWeightedAverageCostUseCaseProvider =
    Provider<CalculateWeightedAverageCostUseCase>(
      (_) => const CalculateWeightedAverageCostUseCase(),
    );

final manageCartUseCaseProvider = Provider<ManageCartUseCase>(
  (_) => const ManageCartUseCase(),
);

final loginUseCaseProvider = Provider<LoginUseCase>(
  (ref) => LoginUseCase(ref.watch(authRepositoryProvider)),
);

final restoreSessionUseCaseProvider = Provider<RestoreSessionUseCase>(
  (ref) => RestoreSessionUseCase(ref.watch(authRepositoryProvider)),
);

final completeSaleUseCaseProvider = Provider<CompleteSaleUseCase>(
  (ref) => CompleteSaleUseCase(
    salesRepository: ref.watch(salesRepositoryProvider),
    calculateTaxUseCase: ref.watch(calculateTaxUseCaseProvider),
  ),
);

final createProductUseCaseProvider = Provider<CreateProductUseCase>(
  (ref) => CreateProductUseCase(ref.watch(catalogRepositoryProvider)),
);

final adjustInventoryUseCaseProvider = Provider<AdjustInventoryUseCase>(
  (ref) => AdjustInventoryUseCase(ref.watch(inventoryRepositoryProvider)),
);

final printReceiptUseCaseProvider = Provider<PrintReceiptUseCase>(
  (ref) => PrintReceiptUseCase(ref.watch(printerRepositoryProvider)),
);

final receiptWidgetCaptureProvider = Provider<ReceiptWidgetCapture>(
  (_) => const ReceiptWidgetCapture(),
);

final connectivityProbeProvider =
    Provider<Future<bool> Function(UserSession session)>((ref) {
      final repo = ref.watch(salesRepositoryProvider);
      return (session) => repo.checkConnectivity(session: session);
    });

final autoSyncIntervalProvider = Provider<Duration?>(
  (_) => const Duration(seconds: 15),
);

/// How often the account/license is re-checked while the app stays open.
final licenseCheckIntervalProvider = Provider<Duration?>(
  (_) => const Duration(minutes: 5),
);

// ---------------------------------------------------------------------------
// Camera Barcode Scanner & Audio/Haptic Feedback Providers
// ---------------------------------------------------------------------------

typedef CameraPreviewBuilder =
    Widget Function(
      BuildContext context,
      void Function(String code) onCodeDetected,
    );

/// True on mobile platforms where the live camera barcode scanner is available.
final cameraScannerAvailableProvider = Provider<bool>(
  (_) =>
      !kIsWeb &&
      (defaultTargetPlatform == TargetPlatform.android ||
          defaultTargetPlatform == TargetPlatform.iOS),
);

/// Optional custom camera preview builder (used by widget tests to simulate
/// live barcode camera detections without platform camera hardware).
final cameraPreviewBuilderProvider = Provider<CameraPreviewBuilder?>(
  (_) => null,
);

/// Audio beep + haptic vibration feedback service for barcode scanning.
final scanFeedbackProvider = Provider<ScanFeedbackService>(
  (_) => const PlatformScanFeedbackService(),
);

/// Cooldown before the live camera accepts the exact same barcode again.
final scannerSameCodeCooldownProvider = Provider<Duration>(
  (_) => const Duration(milliseconds: 1200),
);

/// Minimum settle interval between two distinct barcodes from live camera frames.
final scannerDifferentCodeCooldownProvider = Provider<Duration>(
  (_) => const Duration(milliseconds: 250),
);

/// Clock function used for camera barcode frame cooldown calculations.
final scannerClockProvider = Provider<DateTime Function()>(
  (_) => DateTime.now,
);
