import 'dart:async';

import '../../../../core/utils/backoff_poller.dart';
import '../../domain/entities/payment.dart';

enum PaymentStage {
  /// Open [PaymentFlow.payPage].
  paying,

  /// Asking the server what happened.
  confirming,
  completed,
  failed,

  /// Still pending after [PaymentFlow.confirmFor].
  stillPending,

  /// The server asks for a way to pay that this app doesn't open.
  unavailable,
}

/// One purchase, from the started payment to its result. It is the same for
/// everything the app sells: a product's cubit starts the payment, hands it to
/// [begin], shows each stage and refreshes its own balance on `completed`.
class PaymentFlow {
  PaymentFlow({
    required String Function() newKey,
    required Future<CheckoutStatus?> Function(String paymentId) readStatus,
    required FutureOr<void> Function(PaymentStage stage) onStage,
  }) : _newKey = newKey,
       _readStatus = readStatus,
       _onStage = onStage;

  final String Function() _newKey;

  /// `null` when the status could not be read; the flow keeps waiting.
  final Future<CheckoutStatus?> Function(String paymentId) _readStatus;
  final FutureOr<void> Function(PaymentStage stage) _onStage;

  /// How long to wait for a result before "still pending".
  Duration confirmFor = const Duration(minutes: 3);
  List<Duration> pollDelays = BackoffPoller.defaultDelays;

  String? _paymentId;
  Uri? _payPage;
  PaymentStage? _stage;
  Object? _purchase;
  String? _key;
  BackoffPoller? _poller;
  Timer? _giveUp;
  bool _disposed = false;

  String? get paymentId => _paymentId;

  /// Set while [PaymentStage.paying].
  Uri? get payPage => _payPage;

  /// The `Idempotency-Key` for [purchase] (an amount, a package). Trying the
  /// same purchase again reuses it, so a double tap pays once.
  String keyFor(Object purchase) {
    if (_key == null || _purchase != purchase) {
      _key = _newKey();
      _purchase = purchase;
    }
    return _key!;
  }

  /// The next purchase is a new one, even for the same amount.
  void forgetKey() => _key = null;

  Future<void> begin(StartedPayment payment) async {
    _paymentId = payment.paymentId;
    switch (payment.status) {
      case CheckoutStatus.completed:
        await _enter(PaymentStage.completed);
      case CheckoutStatus.failed:
        await _enter(PaymentStage.failed);
      case CheckoutStatus.pending:
        switch (payment.next) {
          case PaymentRedirect(isTrusted: true, :final url):
            _payPage = url;
            await _enter(PaymentStage.paying);
          case PaymentRedirect() || PaymentStore():
            await _enter(PaymentStage.unavailable);
          case PaymentNone():
            confirm(payment.paymentId);
        }
    }
  }

  /// The pay page closed, by itself or by the user. The payment may have gone
  /// through either way, so only the server's answer counts.
  void payPageClosed() {
    if (_stage == PaymentStage.paying) checkAgain();
  }

  /// Asks the server again, also from "still pending".
  void checkAgain() {
    final id = _paymentId;
    if (id != null) confirm(id);
  }

  /// Waits for the result of [paymentId].
  void confirm(String paymentId) {
    _paymentId = paymentId;
    _stopWaiting();
    _enter(PaymentStage.confirming);
    _poller = BackoffPoller(poll: () => _poll(paymentId), delays: pollDelays)
      ..start();
    _giveUp = Timer(confirmFor, () {
      _stopWaiting();
      _enter(PaymentStage.stillPending);
    });
    unawaited(_poll(paymentId));
  }

  Future<bool> _poll(String id) async {
    final status = await _readStatus(id);
    if (_disposed || _stage != PaymentStage.confirming || id != _paymentId) {
      return true;
    }
    switch (status) {
      case CheckoutStatus.completed:
        unawaited(_enter(PaymentStage.completed));
        return true;
      case CheckoutStatus.failed:
        unawaited(_enter(PaymentStage.failed));
        return true;
      case CheckoutStatus.pending || null:
        return false;
    }
  }

  Future<void> _enter(PaymentStage stage) async {
    if (_disposed) return;
    _stage = stage;
    if (stage != PaymentStage.paying) _payPage = null;
    if (stage != PaymentStage.confirming) _stopWaiting();
    await _onStage(stage);
  }

  void _stopWaiting() {
    _poller?.dispose();
    _poller = null;
    _giveUp?.cancel();
    _giveUp = null;
  }

  void dispose() {
    _disposed = true;
    _stopWaiting();
  }
}
