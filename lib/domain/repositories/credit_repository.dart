import '../entities/credit_entities.dart';
import '../entities/pos_enums.dart';
import '../entities/shop_entities.dart';

abstract class CreditRepository {
  Future<List<Customer>> fetchCustomers({required UserSession session});

  Future<Customer> createCustomer({
    required UserSession session,
    required String name,
    String? phone,
    required int creditLimit,
  });

  Future<List<CreditLedgerEntry>> fetchLedger({
    String? customerId,
    int limit = 100,
  });

  Future<CreditLedgerEntry> recordRepayment({
    required UserSession session,
    required String customerId,
    required int amount,
    required PaymentMethod paymentMethod,
    String? referenceNo,
    String? note,
  });

  Future<void> deleteCustomer({
    required UserSession session,
    required String customerId,
  });
}
