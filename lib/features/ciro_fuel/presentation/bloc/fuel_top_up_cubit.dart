import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/utils/backoff_poller.dart';
import '../../../family_allowance/domain/repositories/allowance_repository.dart';
import '../../data/models/top_up_checkout_model.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_failure.dart';
import '../../domain/entities/top_up.dart';
import '../../domain/repositories/top_up_repository.dart';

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

  /// Still pending after [FuelTopUpCubit.confirmFor].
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

/// Wallet top-up by EdfaPay checkout (R22). One Idempotency-Key per Pay
/// intent: a retry for the same amount (after the email prompt, say) reuses it,
/// a new amount gets a new one, so a double tap makes one checkout.
@injectable
class FuelTopUpCubit extends Cubit<FuelTopUpState> {
  FuelTopUpCubit(this._repository, this._wallet)
    : super(const FuelTopUpState());

  static const int minSar = 10;
  static const int maxSar = 10000;
  static const int maxDigits = 5;

  final TopUpRepository _repository;
  final AllowanceRepository _wallet;

  /// How long to wait for a result before "still pending".
  @visibleForTesting
  Duration confirmFor = const Duration(minutes: 3);

  @visibleForTesting
  List<Duration> pollDelays = BackoffPoller.defaultDelays;

  String? _key;
  int? _keyAmount;
  BackoffPoller? _poller;
  Timer? _giveUp;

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
    if (_key == null || _keyAmount != halalas) {
      _key = _repository.newKey();
      _keyAmount = halalas;
    }
    emit(state.copyWith(step: TopUpStep.creating, clearError: true));
    final result = await _repository.checkout(
      amountHalalas: halalas,
      idempotencyKey: _key!,
      email: email,
    );
    if (isClosed) return;
    await result.fold(_onCheckoutFailure, _onCheckout);
  }

  Future<void> _onCheckout(TopUpCheckout c) async {
    switch (c.status) {
      case TopUpStatus.completed:
        await _finish();
      case TopUpStatus.failed:
        emit(state.copyWith(step: TopUpStep.failed, paymentId: c.paymentId));
      case TopUpStatus.initiating:
      case TopUpStatus.pending:
        if (TopUpCheckoutModel.isTrustedRedirect(c.redirectUrl)) {
          emit(
            state.copyWith(
              step: TopUpStep.paying,
              redirectUrl: c.redirectUrl,
              paymentId: c.paymentId,
            ),
          );
        } else {
          // An open checkout with no page we trust: never open it.
          emit(
            state.copyWith(
              step: TopUpStep.amount,
              error: FuelErrorCode.checkoutUnavailable,
            ),
          );
        }
    }
  }

  Future<void> _onCheckoutFailure(FuelFailure f) async {
    switch (f.code) {
      case FuelErrorCode.checkoutEmailRequired:
        emit(state.copyWith(step: TopUpStep.needsEmail, error: f.code));
      case FuelErrorCode.checkoutUncertain:
        if (f.paymentId != null) {
          emit(state.copyWith(paymentId: f.paymentId));
          _confirm();
        } else {
          emit(state.copyWith(step: TopUpStep.amount, error: f.code));
        }
      default:
        emit(state.copyWith(step: TopUpStep.amount, error: f.code));
    }
  }

  /// The webview reached a return URL.
  void onReturnUrl() => _confirm();

  /// The user closed the webview. The payment may still have gone through.
  void onWebViewClosed() {
    if (state.step == TopUpStep.paying) _confirm();
  }

  void _confirm() {
    final id = state.paymentId;
    if (id == null) {
      emit(state.copyWith(step: TopUpStep.amount));
      return;
    }
    emit(
      state.copyWith(
        step: TopUpStep.confirming,
        clearRedirect: true,
        clearError: true,
      ),
    );
    _poller?.dispose();
    _poller = BackoffPoller(poll: () => _poll(id), delays: pollDelays)..start();
    _giveUp?.cancel();
    _giveUp = Timer(confirmFor, () {
      if (isClosed || state.step != TopUpStep.confirming) return;
      _poller?.stop();
      emit(state.copyWith(step: TopUpStep.stillPending));
    });
    unawaited(_poll(id));
  }

  /// The user taps Check again on "still pending".
  void checkAgain() {
    if (state.paymentId != null) _confirm();
  }

  Future<bool> _poll(String id) async {
    final result = await _repository.status(id);
    if (isClosed || state.step != TopUpStep.confirming) return true;
    return result.fold((_) => false, (c) {
      switch (c.status) {
        case TopUpStatus.completed:
          unawaited(_finish());
          return true;
        case TopUpStatus.failed:
          _stopWaiting();
          emit(state.copyWith(step: TopUpStep.failed));
          return true;
        default:
          return false;
      }
    });
  }

  Future<void> _finish() async {
    _stopWaiting();
    // The balance is read from the server (the webhook credits it); the home
    // card follows the cached wallet.
    await _wallet.refreshMyWallet();
    if (isClosed) return;
    emit(state.copyWith(step: TopUpStep.done, clearError: true));
  }

  /// Starts over after a failure.
  void retry() {
    _key = null;
    emit(
      state.copyWith(
        step: TopUpStep.amount,
        clearError: true,
        clearRedirect: true,
      ),
    );
  }

  void _stopWaiting() {
    _poller?.dispose();
    _poller = null;
    _giveUp?.cancel();
    _giveUp = null;
  }

  @override
  Future<void> close() {
    _stopWaiting();
    return super.close();
  }
}
