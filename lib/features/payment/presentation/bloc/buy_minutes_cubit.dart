import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../ciro_fuel/domain/entities/fuel_failure.dart';
import '../../../translation/domain/repositories/translation_repository.dart';
import '../../domain/entities/minutes_package.dart';
import '../../domain/repositories/minutes_repository.dart';
import 'minutes_shop.dart';
import 'payment_flow.dart';

enum BuyMinutesStep {
  loading,

  /// The packages could not be read.
  loadFailed,

  /// Picking a package. The list is empty when nothing is for sale.
  choosing,

  /// The purchase is on its way to the server.
  starting,

  /// [BuyMinutesState.selected] has a new price, and the user has to agree.
  priceChanged,

  /// The pay page is open.
  paying,
  confirming,
  done,
  failed,
  stillPending,
}

class BuyMinutesState extends Equatable {
  const BuyMinutesState({
    this.step = BuyMinutesStep.loading,
    this.packages = const [],
    this.selected,
    this.remainingSeconds,
    this.payPage,
    this.error,
  });

  final BuyMinutesStep step;
  final List<MinutesPackage> packages;
  final MinutesPackage? selected;

  /// `null` until the server tells it.
  final int? remainingSeconds;

  /// Set while [BuyMinutesStep.paying].
  final Uri? payPage;
  final FuelErrorCode? error;

  /// Moves to [step]. [error] and [payPage] belong to one step only.
  BuyMinutesState to(
    BuyMinutesStep step, {
    List<MinutesPackage>? packages,
    MinutesPackage? selected,
    int? remainingSeconds,
    Uri? payPage,
    FuelErrorCode? error,
  }) => BuyMinutesState(
    step: step,
    packages: packages ?? this.packages,
    selected: selected ?? this.selected,
    remainingSeconds: remainingSeconds ?? this.remainingSeconds,
    payPage: payPage,
    error: error,
  );

  @override
  List<Object?> get props => [
    step,
    packages,
    selected,
    remainingSeconds,
    payPage,
    error,
  ];
}

/// Buying translation minutes: the packages, their price and the balance.
/// [PaymentFlow] does the rest.
@injectable
class BuyMinutesCubit extends Cubit<BuyMinutesState> {
  BuyMinutesCubit(this._repository, this._shop, this._translation)
    : super(const BuyMinutesState());

  final MinutesRepository _repository;
  final MinutesShop _shop;
  final TranslationRepository _translation;

  @visibleForTesting
  late final PaymentFlow flow = PaymentFlow(
    newKey: _repository.newKey,
    readStatus: (id) async =>
        (await _repository.status(id)).fold((_) => null, (status) => status),
    onStage: _onStage,
  );

  Future<void> load() async {
    emit(state.to(BuyMinutesStep.loading));
    unawaited(_readBalance());
    final result = await _shop.load();
    if (isClosed) return;
    result.match(
      (f) => emit(state.to(BuyMinutesStep.loadFailed, error: f.code)),
      (packages) => emit(
        state.to(
          BuyMinutesStep.choosing,
          packages: packages,
          selected: packages.isEmpty ? null : packages[packages.length ~/ 2],
        ),
      ),
    );
  }

  Future<void> _readBalance() async {
    final result = await _translation.remainingSeconds();
    if (isClosed) return;
    result.match(
      (_) {},
      (seconds) => emit(
        state.to(
          state.step,
          remainingSeconds: seconds,
          payPage: state.payPage,
          error: state.error,
        ),
      ),
    );
  }

  void select(MinutesPackage package) {
    if (state.step != BuyMinutesStep.choosing) return;
    emit(state.to(BuyMinutesStep.choosing, selected: package));
  }

  /// Buys the selected package at the price on the screen, also when that is a
  /// new price the user has just agreed to. A second tap does nothing.
  Future<void> buy() async {
    final package = state.selected;
    if (package == null ||
        (state.step != BuyMinutesStep.choosing &&
            state.step != BuyMinutesStep.priceChanged)) {
      return;
    }
    // The key follows the package and its price, so a new price is a new
    // purchase and a repeated one is not.
    final key = flow.keyFor(package);
    emit(state.to(BuyMinutesStep.starting));
    final result = await _repository.buy(package, idempotencyKey: key);
    if (isClosed) return;
    await result.fold((f) async => _onStartFailed(f), (answer) async {
      switch (answer) {
        case MinutesPurchaseStarted(:final payment):
          await flow.begin(payment);
        case MinutesPriceChanged():
          await _askAgain(package);
      }
    });
  }

  /// Nothing was charged. Shows the new price and waits for the user.
  Future<void> _askAgain(MinutesPackage package) async {
    flow.forgetKey();
    final result = await _shop.load();
    if (isClosed) return;
    result.match(
      (f) => emit(state.to(BuyMinutesStep.loadFailed, error: f.code)),
      (packages) {
        final renewed = packages
            .where((p) => p.packageId == package.packageId)
            .firstOrNull;
        emit(
          renewed == null
              // No longer for sale: pick another one.
              ? BuyMinutesState(
                  step: BuyMinutesStep.choosing,
                  packages: packages,
                  selected: packages.firstOrNull,
                  remainingSeconds: state.remainingSeconds,
                  error: FuelErrorCode.notFound,
                )
              : state.to(
                  BuyMinutesStep.priceChanged,
                  packages: packages,
                  selected: renewed,
                ),
        );
      },
    );
  }

  void refuseNewPrice() {
    if (state.step == BuyMinutesStep.priceChanged) {
      emit(state.to(BuyMinutesStep.choosing));
    }
  }

  void _onStartFailed(FuelFailure f) {
    final paymentId = f.paymentId;
    if (f.code == FuelErrorCode.checkoutUncertain && paymentId != null) {
      flow.confirm(paymentId);
      return;
    }
    emit(state.to(BuyMinutesStep.choosing, error: f.code));
  }

  Future<void> _onStage(PaymentStage stage) async {
    switch (stage) {
      case PaymentStage.paying:
        emit(state.to(BuyMinutesStep.paying, payPage: flow.payPage));
      case PaymentStage.confirming:
        emit(state.to(BuyMinutesStep.confirming));
      case PaymentStage.completed:
        flow.forgetKey();
        await _readBalance();
        if (!isClosed) emit(state.to(BuyMinutesStep.done));
      case PaymentStage.failed:
        flow.forgetKey();
        emit(state.to(BuyMinutesStep.failed));
      case PaymentStage.stillPending:
        emit(state.to(BuyMinutesStep.stillPending));
      case PaymentStage.unavailable:
        flow.forgetKey();
        emit(
          state.to(
            BuyMinutesStep.choosing,
            error: FuelErrorCode.checkoutUnavailable,
          ),
        );
    }
  }

  void onPayPageClosed() => flow.payPageClosed();

  void checkAgain() => flow.checkAgain();

  /// Back to the packages after a failed payment.
  void chooseAgain() => emit(state.to(BuyMinutesStep.choosing));

  @override
  Future<void> close() {
    flow.dispose();
    return super.close();
  }
}
