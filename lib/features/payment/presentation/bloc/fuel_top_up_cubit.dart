import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../ciro_fuel/domain/entities/fuel_failure.dart';
import '../../../family_allowance/domain/repositories/allowance_repository.dart';
import '../../domain/repositories/top_up_repository.dart';
import 'payment_flow.dart';

enum TopUpStep {
  /// Typing the amount.
  amount,

  /// `POST /checkout` is on its way.
  creating,

  /// The server wants an email first.
  needsEmail,

  /// The EdfaPay page is open.
  paying,

  /// Asking the server what happened (the page is closed).
  confirming,
  done,
  failed,

  /// Still pending after [PaymentFlow.confirmFor].
  stillPending,
}

class FuelTopUpState extends Equatable {
  const FuelTopUpState({
    this.step = TopUpStep.amount,
    this.amountInput = '',
    this.error,
    this.redirectUrl,
    this.paymentId,
    this.emailInvalid = false,
  });

  final TopUpStep step;

  /// Whole SAR as typed on the numpad.
  final String amountInput;
  final FuelErrorCode? error;
  final Uri? redirectUrl;
  final String? paymentId;
  final bool emailInvalid;

  int? get amountSar => int.tryParse(amountInput);
  int? get amountHalalas => amountSar == null ? null : amountSar! * 100;

  bool get amountValid {
    final sar = amountSar;
    return sar != null &&
        sar >= FuelTopUpCubit.minSar &&
        sar <= FuelTopUpCubit.maxSar;
  }

  bool get busy =>
      step == TopUpStep.creating ||
      step == TopUpStep.confirming ||
      step == TopUpStep.paying;

  FuelTopUpState copyWith({
    TopUpStep? step,
    String? amountInput,
    FuelErrorCode? error,
    bool clearError = false,
    Uri? redirectUrl,
    bool clearRedirect = false,
    String? paymentId,
    bool? emailInvalid,
  }) => FuelTopUpState(
    step: step ?? this.step,
    amountInput: amountInput ?? this.amountInput,
    error: clearError ? null : (error ?? this.error),
    redirectUrl: clearRedirect ? null : (redirectUrl ?? this.redirectUrl),
    paymentId: paymentId ?? this.paymentId,
    emailInvalid: emailInvalid ?? this.emailInvalid,
  );

  @override
  List<Object?> get props => [
    step,
    amountInput,
    error,
    redirectUrl,
    paymentId,
    emailInvalid,
  ];
}

/// Wallet top-up by EdfaPay checkout (R22): the amount, the email prompt and
/// the wallet's balance. [PaymentFlow] does the rest.
@injectable
class FuelTopUpCubit extends Cubit<FuelTopUpState> {
  FuelTopUpCubit(this._repository, this._wallet)
    : super(const FuelTopUpState());

  static const int minSar = 10;
  static const int maxSar = 10000;
  static const int maxDigits = 5;

  final TopUpRepository _repository;
  final AllowanceRepository _wallet;

  @visibleForTesting
  late final PaymentFlow flow = PaymentFlow(
    newKey: _repository.newKey,
    readStatus: (id) async =>
        (await _repository.status(id)).fold((_) => null, (c) => c.status),
    onStage: _onStage,
  );

  void typeDigit(String digit) {
    if (state.busy || state.step == TopUpStep.needsEmail) return;
    final next = state.amountInput == '0' ? digit : state.amountInput + digit;
    if (next.length > maxDigits) return;
    emit(
      state.copyWith(
        amountInput: next,
        clearError: true,
        step: TopUpStep.amount,
      ),
    );
  }

  void backspace() {
    if (state.busy || state.amountInput.isEmpty) return;
    emit(
      state.copyWith(
        amountInput: state.amountInput.substring(
          0,
          state.amountInput.length - 1,
        ),
        clearError: true,
        step: TopUpStep.amount,
      ),
    );
  }

  /// Pay: starts a checkout. A second tap while one is on its way is ignored.
  Future<void> pay() => _start(email: null);

  /// After the email prompt: the same key, now with the address.
  Future<void> submitEmail(String email) async {
    final trimmed = email.trim();
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(trimmed)) {
      emit(state.copyWith(emailInvalid: true));
      return;
    }
    emit(state.copyWith(emailInvalid: false));
    await _start(email: trimmed);
  }

  Future<void> _start({required String? email}) async {
    if (state.step == TopUpStep.creating || !state.amountValid) return;
    final halalas = state.amountHalalas!;
    final key = flow.keyFor(halalas);
    emit(state.copyWith(step: TopUpStep.creating, clearError: true));
    final result = await _repository.checkout(
      amountHalalas: halalas,
      idempotencyKey: key,
      email: email,
    );
    if (isClosed) return;
    await result.fold(
      (f) async => _onCheckoutFailure(f),
      (c) => flow.begin(c.started),
    );
  }

  Future<void> _onStage(PaymentStage stage) async {
    switch (stage) {
      case PaymentStage.paying:
        emit(
          state.copyWith(
            step: TopUpStep.paying,
            redirectUrl: flow.payPage,
            paymentId: flow.paymentId,
          ),
        );
      case PaymentStage.confirming:
        emit(
          state.copyWith(
            step: TopUpStep.confirming,
            paymentId: flow.paymentId,
            clearRedirect: true,
            clearError: true,
          ),
        );
      case PaymentStage.completed:
        // The balance is read from the server (the webhook credits it); the
        // home card follows the cached wallet.
        await _wallet.refreshMyWallet();
        if (isClosed) return;
        emit(state.copyWith(step: TopUpStep.done, clearError: true));
      case PaymentStage.failed:
        emit(state.copyWith(step: TopUpStep.failed, paymentId: flow.paymentId));
      case PaymentStage.stillPending:
        emit(state.copyWith(step: TopUpStep.stillPending));
      case PaymentStage.unavailable:
        emit(
          state.copyWith(
            step: TopUpStep.amount,
            error: FuelErrorCode.checkoutUnavailable,
          ),
        );
    }
  }

  void _onCheckoutFailure(FuelFailure f) {
    final paymentId = f.paymentId;
    if (f.code == FuelErrorCode.checkoutUncertain && paymentId != null) {
      flow.confirm(paymentId);
      return;
    }
    emit(
      state.copyWith(
        step: f.code == FuelErrorCode.checkoutEmailRequired
            ? TopUpStep.needsEmail
            : TopUpStep.amount,
        error: f.code,
      ),
    );
  }

  /// The pay page closed, by itself or by the user.
  void onPayPageClosed() => flow.payPageClosed();

  /// The user taps Check again on "still pending".
  void checkAgain() => flow.checkAgain();

  /// Starts over after a failure.
  void retry() {
    flow.forgetKey();
    emit(
      state.copyWith(
        step: TopUpStep.amount,
        clearError: true,
        clearRedirect: true,
      ),
    );
  }

  @override
  Future<void> close() {
    flow.dispose();
    return super.close();
  }
}
