import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/shift_entities.dart';
import '../../domain/entities/shop_entities.dart';
import '../../domain/repositories/shift_repository.dart';
import '../local/datasources/local_datasource_interfaces.dart';

class ShiftRepositoryImpl implements ShiftRepository {
  ShiftRepositoryImpl({required ShiftLocalDataSource localDataSource})
    : _local = localDataSource;

  final ShiftLocalDataSource _local;

  @override
  Future<ShiftRecord?> getOpenShift({required String counterId}) {
    return _local.getOpenShift(counterId);
  }

  @override
  Future<List<ShiftRecord>> getShiftHistory({
    required String counterId,
    int limit = 30,
  }) {
    return _local.getShiftHistory(counterId: counterId, limit: limit);
  }

  @override
  Future<ShiftRecord> openShift({
    required UserSession session,
    required int openingCash,
    String? note,
  }) {
    return _local.openLocalShift(
      session: session,
      openingCash: openingCash,
      note: note,
    );
  }

  @override
  Future<ShiftReportSummary> getShiftReport({required ShiftRecord shift}) {
    return _local.buildShiftReport(shift);
  }

  @override
  Future<ShiftReportSummary> closeShift({
    required UserSession session,
    required String shiftId,
    required int actualCash,
    String? note,
  }) {
    return _local.closeLocalShift(
      session: session,
      shiftId: shiftId,
      actualCash: actualCash,
      note: note,
    );
  }

  @override
  Future<CashDrawerMovement> recordCashMovement({
    required UserSession session,
    required String shiftId,
    required CashMovementType type,
    required int amount,
    required String reason,
    String? note,
  }) {
    return _local.recordCashDrawerMovement(
      session: session,
      shiftId: shiftId,
      type: type,
      amount: amount,
      reason: reason,
      note: note,
    );
  }
}
