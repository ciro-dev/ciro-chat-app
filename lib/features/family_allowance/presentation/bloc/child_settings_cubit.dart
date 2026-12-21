import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/services/biometric_gate_service.dart';
import '../../domain/entities/allowance_settings.dart';
import '../../domain/entities/money.dart';
import '../../domain/entities/spending_category.dart';
import '../../domain/repositories/allowance_repository.dart';
import '../widgets/allowance_error_text.dart';

enum ChildSettingsStatus { loading, ready, saving, saved, cancelled, failure }

enum SettingsField { monthly, dailyLimit, perPurchaseMax }

/// What the parent typed in the settings form, before validation.
class SettingsDraft extends Equatable {
  final String monthly;
  final String dailyLimit;
  final String perPurchaseMax;
  final int payoutDay;
  final Set<SpendingCategory> blockedCategories;
  final bool purchaseNotifications;

  const SettingsDraft({
    required this.monthly,
    required this.dailyLimit,
    required this.perPurchaseMax,
    required this.payoutDay,
    required this.blockedCategories,
    required this.purchaseNotifications,
  });

  @override
  List<Object?> get props => [
    monthly,
    dailyLimit,
    perPurchaseMax,
    payoutDay,
    blockedCategories,
    purchaseNotifications,
  ];
}

class ChildSettingsState extends Equatable {
  final ChildSettingsStatus status;
  final AllowanceSettings? settings;

  /// Field → `invalid` | `zero` | `PER_PURCHASE_ABOVE_DAILY_LIMIT`.
  final Map<SettingsField, String> fieldErrors;
  final String? errorCode;

  const ChildSettingsState({
    this.status = ChildSettingsStatus.loading,
    this.settings,
    this.fieldErrors = const {},
    this.errorCode,
  });

  ChildSettingsState copyWith({
    ChildSettingsStatus? status,
    AllowanceSettings? settings,
    Map<SettingsField, String>? fieldErrors,
    String? errorCode,
    bool clearError = false,
  }) => ChildSettingsState(
    status: status ?? this.status,
    settings: settings ?? this.settings,
    fieldErrors: fieldErrors ?? this.fieldErrors,
    errorCode: clearError ? null : (errorCode ?? this.errorCode),
  );

  @override
  List<Object?> get props => [status, settings, fieldErrors, errorCode];
}

/// Parent's allowance settings form (FR-010..014). Saving is online-only and
/// needs the device unlock first (constitution III, FR-014).
@injectable
class ChildSettingsCubit extends Cubit<ChildSettingsState> {
  ChildSettingsCubit(this._repository, this._gate)
    : super(const ChildSettingsState());

  final AllowanceRepository _repository;
  final BiometricGateService _gate;
  StreamSubscription<AllowanceSettings?>? _sub;
  String? _childId;

  void load(String childId) {
    _childId = childId;
    _sub?.cancel();
    _sub = _repository.watchSettings(childId).listen((settings) {
      if (settings == null) return;
      final busy = state.status == ChildSettingsStatus.saving;
      emit(
        state.copyWith(
          settings: settings,
          status: busy || state.status == ChildSettingsStatus.saved
              ? state.status
              : ChildSettingsStatus.ready,
        ),
      );
    });
    _refresh(childId);
  }

  Future<void> _refresh(String childId) async {
    final result = await _repository.refreshChildSettings(childId);
    if (isClosed) return;
    result.fold((failure) {
      if (state.settings == null) {
        emit(
          state.copyWith(
            status: ChildSettingsStatus.failure,
            errorCode: allowanceErrorCodeOf(failure) ?? 'generic',
          ),
        );
      }
    }, (_) {});
  }

  Future<void> retry() async {
    final id = _childId;
    if (id == null) return;
    emit(state.copyWith(status: ChildSettingsStatus.loading, clearError: true));
    await _refresh(id);
  }

  static String? _amountError(String text, {required bool allowZero}) {
    final money = Money.tryParse(text);
    if (money == null) return 'invalid';
    if (!allowZero && money.isZero) return 'zero';
    return null;
  }

  Map<SettingsField, String> validate(SettingsDraft draft) {
    final errors = <SettingsField, String>{};
    final monthly = _amountError(draft.monthly, allowZero: true);
    final daily = _amountError(draft.dailyLimit, allowZero: false);
    final perPurchase = _amountError(draft.perPurchaseMax, allowZero: false);
    if (monthly != null) errors[SettingsField.monthly] = monthly;
    if (daily != null) errors[SettingsField.dailyLimit] = daily;
    if (perPurchase != null) errors[SettingsField.perPurchaseMax] = perPurchase;
    if (daily == null && perPurchase == null) {
      final dailyMoney = Money.tryParse(draft.dailyLimit)!;
      final perPurchaseMoney = Money.tryParse(draft.perPurchaseMax)!;
      if (perPurchaseMoney > dailyMoney) {
        errors[SettingsField.perPurchaseMax] = 'PER_PURCHASE_ABOVE_DAILY_LIMIT';
      }
    }
    return errors;
  }

  /// [reason] is the localized biometric prompt.
  Future<void> save(SettingsDraft draft, {required String reason}) async {
    final current = state.settings;
    final childId = current?.childId ?? _childId;
    if (childId == null || state.status == ChildSettingsStatus.saving) return;

    final errors = validate(draft);
    if (errors.isNotEmpty) {
      emit(
        state.copyWith(
          status: ChildSettingsStatus.ready,
          fieldErrors: errors,
          clearError: true,
        ),
      );
      return;
    }
    emit(state.copyWith(fieldErrors: const {}, clearError: true));

    final gate = await _gate.confirm(reason);
    if (isClosed) return;
    if (gate == BiometricResult.cancelled) {
      emit(state.copyWith(status: ChildSettingsStatus.cancelled));
      return;
    }
    if (gate == BiometricResult.unavailable) {
      emit(
        state.copyWith(
          status: ChildSettingsStatus.failure,
          errorCode: 'BIOMETRIC_UNAVAILABLE',
        ),
      );
      return;
    }

    final updated = AllowanceSettings(
      childId: childId,
      monthlyAmount: Money.tryParse(draft.monthly)!,
      payoutDay: draft.payoutDay.clamp(1, 31),
      dailyLimit: Money.tryParse(draft.dailyLimit)!,
      perPurchaseMax: Money.tryParse(draft.perPurchaseMax)!,
      blockedCategories: draft.blockedCategories
          .where((c) => !c.isAlwaysBlocked)
          .toList(growable: false),
      purchaseNotifications: draft.purchaseNotifications,
    );
    emit(state.copyWith(status: ChildSettingsStatus.saving));
    final result = await _repository.updateSettings(updated);
    if (isClosed) return;
    result.fold(
      (failure) {
        final code = allowanceErrorCodeOf(failure) ?? 'generic';
        emit(
          state.copyWith(
            status: ChildSettingsStatus.failure,
            errorCode: code,
            fieldErrors: code == 'PER_PURCHASE_ABOVE_DAILY_LIMIT'
                ? const {
                    SettingsField.perPurchaseMax:
                        'PER_PURCHASE_ABOVE_DAILY_LIMIT',
                  }
                : null,
          ),
        );
      },
      (saved) => emit(
        state.copyWith(status: ChildSettingsStatus.saved, settings: saved),
      ),
    );
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    return super.close();
  }
}
