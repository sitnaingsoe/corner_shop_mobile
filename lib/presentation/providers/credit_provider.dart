import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/credit_entities.dart';
import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/shop_entities.dart';
import '../../domain/errors/pos_failure.dart';
import '../../domain/repositories/credit_repository.dart';
import 'auth_provider.dart';
import 'cart_provider.dart';
import 'catalog_provider.dart';
import 'di_providers.dart';
import 'inventory_provider.dart';
import 'shift_provider.dart';

class CreditState {
  const CreditState({
    this.customers = const [],
    this.ledger = const [],
    this.selectedCustomerId,
    this.isLoading = false,
    this.isSubmitting = false,
    this.errorMessage,
  });

  final List<Customer> customers;
  final List<CreditLedgerEntry> ledger;
  final String? selectedCustomerId;
  final bool isLoading;
  final bool isSubmitting;
  final String? errorMessage;

  int get totalReceivable =>
      customers.fold<int>(0, (sum, c) => sum + c.creditBalance);

  int get indebtedCustomerCount =>
      customers.where((c) => c.creditBalance > 0).length;

  CreditState copyWith({
    List<Customer>? customers,
    List<CreditLedgerEntry>? ledger,
    Object? selectedCustomerId = _sentinel,
    bool? isLoading,
    bool? isSubmitting,
    Object? errorMessage = _sentinel,
  }) {
    return CreditState(
      customers: customers ?? this.customers,
      ledger: ledger ?? this.ledger,
      selectedCustomerId: identical(selectedCustomerId, _sentinel)
          ? this.selectedCustomerId
          : selectedCustomerId as String?,
      isLoading: isLoading ?? this.isLoading,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      errorMessage: identical(errorMessage, _sentinel)
          ? this.errorMessage
          : errorMessage as String?,
    );
  }
}

const Object _sentinel = Object();

final creditNotifierProvider = NotifierProvider<CreditNotifier, CreditState>(
  CreditNotifier.new,
);

/// Manages customer credit balances, partial/full debt repayments, and credit ledger history.
class CreditNotifier extends Notifier<CreditState> {
  @override
  CreditState build() => const CreditState();

  CreditRepository get _repo => ref.read(creditRepositoryProvider);

  Future<void> refreshCreditState({
    UserSession? session,
    String? customerId,
  }) async {
    final activeSession = session ?? ref.read(authNotifierProvider).session;
    if (activeSession == null) return;
    final targetCustomerId = customerId ?? state.selectedCustomerId;

    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final results = await Future.wait([
        _repo.fetchCustomers(session: activeSession),
        _repo.fetchLedger(customerId: targetCustomerId),
      ]);
      state = state.copyWith(
        customers: results[0] as List<Customer>,
        ledger: results[1] as List<CreditLedgerEntry>,
        isLoading: false,
      );
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'အကြွေးစာရင်း ဖတ်၍မရပါ။',
      );
    }
  }

  Future<void> filterByCustomer(String? customerId) async {
    state = state.copyWith(selectedCustomerId: customerId);
    await refreshCreditState(customerId: customerId);
  }

  Future<Customer?> createCustomer({
    required String name,
    String? phone,
    required int creditLimit,
  }) async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null) return null;

    state = state.copyWith(isSubmitting: true, errorMessage: null);
    try {
      final created = await _repo.createCustomer(
        session: session,
        name: name,
        phone: phone,
        creditLimit: creditLimit,
      );
      await Future.wait([
        refreshCreditState(session: session),
        ref
            .read(catalogNotifierProvider.notifier)
            .refreshCatalog(session: session),
      ]);
      state = state.copyWith(isSubmitting: false);
      return created;
    } on PosException catch (e) {
      state = state.copyWith(isSubmitting: false, errorMessage: e.message);
      return null;
    } catch (_) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'ဖောက်သည် ထည့်သွင်း၍ မရပါ။',
      );
      return null;
    }
  }

  Future<CreditLedgerEntry?> recordRepayment({
    required String customerId,
    required int amount,
    required PaymentMethod paymentMethod,
    String? referenceNo,
    String? note,
  }) async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null) return null;

    state = state.copyWith(isSubmitting: true, errorMessage: null);
    try {
      final entry = await _repo.recordRepayment(
        session: session,
        customerId: customerId,
        amount: amount,
        paymentMethod: paymentMethod,
        referenceNo: referenceNo,
        note: note,
      );
      await Future.wait([
        refreshCreditState(session: session),
        ref
            .read(catalogNotifierProvider.notifier)
            .refreshCatalog(session: session),
        ref
            .read(shiftNotifierProvider.notifier)
            .refreshShiftState(session: session),
        ref.read(inventoryNotifierProvider.notifier).refreshReports(),
      ]);
      state = state.copyWith(isSubmitting: false);
      return entry;
    } on PosException catch (e) {
      state = state.copyWith(isSubmitting: false, errorMessage: e.message);
      return null;
    } catch (_) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'အကြွေးပြန်ဆပ်မှု မှတ်တမ်းတင်၍ မရပါ။',
      );
      return null;
    }
  }

  Future<bool> deleteCustomer(String customerId) async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null) return false;
    if (!session.role.canDeleteCustomer) {
      state = state.copyWith(
        errorMessage:
            'ဖောက်သည် ဖျက်ပိုင်ခွင့် ဆိုင်ပိုင်ရှင် (Owner) တွင်သာ ရှိပါသည်။',
      );
      return false;
    }

    state = state.copyWith(isSubmitting: true, errorMessage: null);
    try {
      await _repo.deleteCustomer(session: session, customerId: customerId);
      ref.read(cartNotifierProvider.notifier).clearCustomerIfDeleted(customerId);
      final nextSelectedId =
          state.selectedCustomerId == customerId ? null : state.selectedCustomerId;
      state = state.copyWith(selectedCustomerId: nextSelectedId);
      await Future.wait([
        refreshCreditState(session: session, customerId: nextSelectedId),
        ref
            .read(catalogNotifierProvider.notifier)
            .refreshCatalog(session: session),
      ]);
      state = state.copyWith(isSubmitting: false);
      return true;
    } on PosException catch (e) {
      state = state.copyWith(isSubmitting: false, errorMessage: e.message);
      return false;
    } catch (_) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'ဖောက်သည် ဖျက်၍ မရပါ။',
      );
      return false;
    }
  }

  void reset() {
    state = const CreditState();
  }
}
