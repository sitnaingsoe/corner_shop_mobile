import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/pos_enums.dart';
import '../../domain/entities/shift_entities.dart';
import '../../domain/entities/shop_entities.dart';
import '../../domain/errors/pos_failure.dart';
import '../../domain/repositories/shift_repository.dart';
import 'auth_provider.dart';
import 'di_providers.dart';
import 'inventory_provider.dart';

class ShiftState {
  const ShiftState({
    this.openShift,
    this.activeReport,
    this.shiftHistory = const [],
    this.isLoading = false,
    this.isSubmitting = false,
    this.errorMessage,
  });

  final ShiftRecord? openShift;
  final ShiftReportSummary? activeReport;
  final List<ShiftRecord> shiftHistory;
  final bool isLoading;
  final bool isSubmitting;
  final String? errorMessage;

  bool get hasOpenShift => openShift != null;

  ShiftState copyWith({
    Object? openShift = _sentinel,
    Object? activeReport = _sentinel,
    List<ShiftRecord>? shiftHistory,
    bool? isLoading,
    bool? isSubmitting,
    Object? errorMessage = _sentinel,
  }) {
    return ShiftState(
      openShift: identical(openShift, _sentinel)
          ? this.openShift
          : openShift as ShiftRecord?,
      activeReport: identical(activeReport, _sentinel)
          ? this.activeReport
          : activeReport as ShiftReportSummary?,
      shiftHistory: shiftHistory ?? this.shiftHistory,
      isLoading: isLoading ?? this.isLoading,
      isSubmitting: isSubmitting ?? this.isSubmitting,
      errorMessage: identical(errorMessage, _sentinel)
          ? this.errorMessage
          : errorMessage as String?,
    );
  }
}

const Object _sentinel = Object();

final shiftNotifierProvider = NotifierProvider<ShiftNotifier, ShiftState>(
  ShiftNotifier.new,
);

/// Manages Shift Open/Close (X-Report & Z-Report) and Cash In / Cash Out petty cash movements.
class ShiftNotifier extends Notifier<ShiftState> {
  @override
  ShiftState build() => const ShiftState();

  ShiftRepository get _shiftRepo => ref.read(shiftRepositoryProvider);

  Future<void> refreshShiftState({UserSession? session}) async {
    final activeSession = session ?? ref.read(authNotifierProvider).session;
    if (activeSession == null) return;

    state = state.copyWith(isLoading: true, errorMessage: null);
    try {
      final counterId = activeSession.counter.id;
      final results = await Future.wait([
        _shiftRepo.getOpenShift(counterId: counterId),
        _shiftRepo.getShiftHistory(counterId: counterId),
      ]);
      final openShift = results[0] as ShiftRecord?;
      final history = results[1] as List<ShiftRecord>;
      final activeReport = openShift != null
          ? await _shiftRepo.getShiftReport(shift: openShift)
          : null;

      state = state.copyWith(
        openShift: openShift,
        activeReport: activeReport,
        shiftHistory: history,
        isLoading: false,
      );
    } catch (_) {
      state = state.copyWith(
        isLoading: false,
        errorMessage: 'ဆိုင်းအချက်အလက် ဖတ်၍မရပါ။',
      );
    }
  }

  Future<ShiftRecord?> openShift({
    required int openingCash,
    String? note,
  }) async {
    final session = ref.read(authNotifierProvider).session;
    if (session == null) return null;

    state = state.copyWith(isSubmitting: true, errorMessage: null);
    try {
      final shift = await _shiftRepo.openShift(
        session: session,
        openingCash: openingCash,
        note: note,
      );
      await Future.wait([
        refreshShiftState(session: session),
        ref.read(inventoryNotifierProvider.notifier).refreshReports(),
      ]);
      state = state.copyWith(isSubmitting: false);
      return shift;
    } on PosException catch (e) {
      state = state.copyWith(isSubmitting: false, errorMessage: e.message);
      return null;
    } catch (_) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'ဆိုင်ဖွင့်မှု မအောင်မြင်ပါ။',
      );
      return null;
    }
  }

  Future<CashDrawerMovement?> recordCashMovement({
    required CashMovementType type,
    required int amount,
    required String reason,
    String? note,
  }) async {
    final session = ref.read(authNotifierProvider).session;
    final openShift = state.openShift;
    if (session == null || openShift == null) {
      state = state.copyWith(
        errorMessage: 'ငွေသွင်း/ငွေထုတ် မှတ်တမ်းတင်ရန် ဆိုင်အရင်ဖွင့်ပါ။',
      );
      return null;
    }

    state = state.copyWith(isSubmitting: true, errorMessage: null);
    try {
      final movement = await _shiftRepo.recordCashMovement(
        session: session,
        shiftId: openShift.id,
        type: type,
        amount: amount,
        reason: reason,
        note: note,
      );
      await Future.wait([
        refreshShiftState(session: session),
        ref.read(inventoryNotifierProvider.notifier).refreshReports(),
      ]);
      state = state.copyWith(isSubmitting: false);
      return movement;
    } on PosException catch (e) {
      state = state.copyWith(isSubmitting: false, errorMessage: e.message);
      return null;
    } catch (_) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'အသေးသုံး မှတ်တမ်းတင်၍ မရပါ။',
      );
      return null;
    }
  }

  Future<ShiftReportSummary?> closeShift({
    required int actualCash,
    String? note,
  }) async {
    final session = ref.read(authNotifierProvider).session;
    final openShift = state.openShift;
    if (session == null || openShift == null) {
      state = state.copyWith(errorMessage: 'ဖွင့်ထားသော ဆိုင်းမရှိပါ။');
      return null;
    }

    state = state.copyWith(isSubmitting: true, errorMessage: null);
    try {
      final zReport = await _shiftRepo.closeShift(
        session: session,
        shiftId: openShift.id,
        actualCash: actualCash,
        note: note,
      );
      await Future.wait([
        refreshShiftState(session: session),
        ref.read(inventoryNotifierProvider.notifier).refreshReports(),
      ]);
      state = state.copyWith(isSubmitting: false);
      return zReport;
    } on PosException catch (e) {
      state = state.copyWith(isSubmitting: false, errorMessage: e.message);
      return null;
    } catch (_) {
      state = state.copyWith(
        isSubmitting: false,
        errorMessage: 'ဆိုင်ပိတ် စာရင်းချုပ်၍ မရပါ။',
      );
      return null;
    }
  }

  Future<ShiftReportSummary?> loadZReport(ShiftRecord shift) async {
    try {
      return await _shiftRepo.getShiftReport(shift: shift);
    } catch (_) {
      return null;
    }
  }

  void reset() {
    state = const ShiftState();
  }
}
