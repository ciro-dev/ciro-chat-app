import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../ciro_fuel/domain/entities/fuel_failure.dart';
import '../../../translation/domain/repositories/translation_repository.dart';
import '../../domain/entities/minutes_package.dart';
import '../../domain/entities/payment.dart';
import '../../domain/repositories/minutes_repository.dart';
import 'apple_purchases.dart';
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

  /// On iPhone: a parent has to approve the purchase. Nothing was paid.
  waitingForApproval,

  /// On iPhone: paid, but the server can't be reached. The app keeps trying.
  onTheWay,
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
  BuyMinutesCubit(this._repository, this._shop, this._translation, this._apple)
    : super(const BuyMinutesState()) {
    _appleUpdates = _apple.updates.listen(_onApple);
  }

  final MinutesRepository _repository;
  final ApplePurchases _apple;
  late final StreamSubscription<ApplePurchaseUpdate> _appleUpdates;

  /// The product being bought from Apple.
  String? _appleProduct;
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
  Future<void> buy() => _buy();

  Future<void> _buy({bool again = false}) async {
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
          await _pay(package, payment);
        case MinutesPriceChanged():
          await _askAgain(package, again: again);
      }
    });
  }

  Future<void> _pay(MinutesPackage package, StartedPayment payment) async {
    final next = payment.next;
    if (package.storePrice == null ||
        payment.status != CheckoutStatus.pending ||
        next is PaymentNone) {
      return flow.begin(payment);
    }
    // What Apple sells is paid with Apple only, never on a page of the app.
    if (next is! PaymentStore) return _onStage(PaymentStage.unavailable);
    _appleProduct = next.storeProductId;
    await _apple.buy(next, paymentId: payment.paymentId);
  }

  void _onApple(ApplePurchaseUpdate update) {
    if (update.productId != _appleProduct) return;
    switch (update.stage) {
      case ApplePurchaseStage.sending:
        emit(state.to(BuyMinutesStep.confirming));
      case ApplePurchaseStage.completed:
        unawaited(_onStage(PaymentStage.completed));
      case ApplePurchaseStage.onTheWay:
        emit(state.to(BuyMinutesStep.onTheWay));
      case ApplePurchaseStage.notConfirmed:
        emit(state.to(BuyMinutesStep.stillPending));
      case ApplePurchaseStage.waitingForApproval:
        flow.forgetKey();
        emit(state.to(BuyMinutesStep.waitingForApproval));
      case ApplePurchaseStage.cancelled:
        emit(state.to(BuyMinutesStep.choosing));
      case ApplePurchaseStage.failed:
        unawaited(_onStage(PaymentStage.failed));
    }
  }

  /// Nothing was charged. Shows the new price and waits for the user.
  Future<void> _askAgain(MinutesPackage package, {required bool again}) async {
    flow.forgetKey();
    final result = await _shop.load();
    if (isClosed) return;
    result.match(
      (f) => emit(state.to(BuyMinutesStep.loadFailed, error: f.code)),
      (packages) {
        final renewed = packages
            .where((p) => p.packageId == package.packageId)
            .firstOrNull;
        if (renewed?.storePrice != null) {
          // The user sees and agrees to Apple's price, and that is another one
          // than the server's.
          emit(
            state.to(
              BuyMinutesStep.choosing,
              packages: packages,
              selected: renewed,
              error: again ? FuelErrorCode.checkoutUnavailable : null,
            ),
          );
          if (!again) unawaited(_buy(again: true));
          return;
        }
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

  Future<void> checkAgain() async {
    if (_appleProduct == null) return flow.checkAgain();
    emit(state.to(BuyMinutesStep.confirming));
    final sent = await _apple.sendAgain();
    if (!sent && !isClosed) emit(state.to(BuyMinutesStep.stillPending));
  }

  /// Back to the packages after a failed payment.
  void chooseAgain() => emit(state.to(BuyMinutesStep.choosing));

  @override
  Future<void> close() async {
    flow.dispose();
    await _appleUpdates.cancel();
    return super.close();
  }
}
