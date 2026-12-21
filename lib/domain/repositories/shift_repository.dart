import '../entities/pos_enums.dart';
import '../entities/shift_entities.dart';
import '../entities/shop_entities.dart';

abstract class ShiftRepository {
  Future<ShiftRecord?> getOpenShift({required String counterId});

  Future<List<ShiftRecord>> getShiftHistory({
    required String counterId,
    int limit = 30,
  });

  Future<ShiftRecord> openShift({
    required UserSession session,
    required int openingCash,
    String? note,
  });

  Future<ShiftReportSummary> getShiftReport({required ShiftRecord shift});

  Future<ShiftReportSummary> closeShift({
    required UserSession session,
    required String shiftId,
    required int actualCash,
    String? note,
  });

  Future<CashDrawerMovement> recordCashMovement({
    required UserSession session,
    required String shiftId,
    required CashMovementType type,
    required int amount,
    required String reason,
    String? note,
  });
}
