import '../../domain/entities/credit_entities.dart';
import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/shop_entities.dart';
import '../../domain/repositories/credit_repository.dart';
import '../local/datasources/local_datasource_interfaces.dart';

class CreditRepositoryImpl implements CreditRepository {
  CreditRepositoryImpl({required CreditLocalDataSource localDataSource})
    : _local = localDataSource;

  final CreditLocalDataSource _local;

  @override
  Future<List<Customer>> fetchCustomers({required UserSession session}) async {
    return _local.getCustomers();
  }

  @override
  Future<Customer> createCustomer({
    required UserSession session,
    required String name,
    String? phone,
    required int creditLimit,
  }) async {
    return _local.createLocalCustomer(
      name: name,
      phone: phone,
      creditLimit: creditLimit,
    );
  }

  @override
  Future<List<CreditLedgerEntry>> fetchLedger({
    String? customerId,
    int limit = 100,
  }) async {
    return _local.getCreditLedger(customerId: customerId, limit: limit);
  }

  @override
  Future<CreditLedgerEntry> recordRepayment({
    required UserSession session,
    required String customerId,
    required int amount,
    required PaymentMethod paymentMethod,
    String? referenceNo,
    String? note,
  }) async {
    return _local.recordCreditRepayment(
      session: session,
      customerId: customerId,
      amount: amount,
      paymentMethod: paymentMethod,
      referenceNo: referenceNo,
      note: note,
    );
  }

  @override
  Future<void> deleteCustomer({
    required UserSession session,
    required String customerId,
  }) async {
    return _local.deleteLocalCustomer(
      session: session,
      customerId: customerId,
    );
  }
}
