import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/utils/backoff_poller.dart';
import '../../../auth/presentation/bloc/auth_cubit.dart';
import '../../../ciro_fuel/domain/entities/fuel_failure.dart';
import '../../domain/entities/payment.dart';
import '../../domain/repositories/minutes_repository.dart';
import '../../domain/services/app_store.dart';

enum ApplePurchaseStage {
  /// A parent has to approve it. Nothing was paid.
  waitingForApproval,

  /// Paid, and the server is being told.
  sending,
  completed,

  /// Paid, but the server can't be reached. The app keeps trying.
  onTheWay,

  /// Paid, but the server doesn't confirm it. The purchase stays open, and
  /// the next launch tries again.
  notConfirmed,
  cancelled,
  failed,
}

class ApplePurchaseUpdate {
  const ApplePurchaseUpdate(this.productId, this.stage);

  final String productId;
  final ApplePurchaseStage stage;
}

/// Brings every Apple purchase to the server, whatever happens to the screen
/// it was started on. It listens from app start, because a purchase that was
/// interrupted comes back on the next launch.
@lazySingleton
class ApplePurchases {
  ApplePurchases(this._store, this._repository, this._auth);

  final AppStore _store;
  final MinutesRepository _repository;
  final AuthCubit _auth;

  final _updates = StreamController<ApplePurchaseUpdate>.broadcast();
  StreamSubscription<StorePurchase>? _purchases;
  StreamSubscription<AuthState>? _signIns;

  /// Paid and not confirmed by the server yet, by transaction id.
  final _open = <String, StorePurchase>{};
  final _finished = <String>{};

  /// The server refused these, so trying again soon does not help.
  final _refused = <String>{};
  final _sending = <String>{};

  /// The payment the server started for a product.
  final _paymentIds = <String, String>{};
  BackoffPoller? _retries;

  static const _retryDelays = [
    Duration(seconds: 3),
    Duration(seconds: 10),
    Duration(seconds: 30),
    Duration(minutes: 1),
    Duration(minutes: 5),
  ];

  Stream<ApplePurchaseUpdate> get updates => _updates.stream;

  void start() {
    if (!_store.isHere || _purchases != null) return;
    _purchases = _store.purchases.listen(
      _onPurchase,
      onError: (Object e) => debugPrint('[ApplePurchases] Store error: $e'),
    );
    // A purchase can come back before the user has signed in.
    _signIns = _auth.stream.listen((auth) {
      if (auth is! Authenticated) return;
      _refused.clear();
      unawaited(sendAgain());
    });
  }

  /// Opens Apple's payment sheet for a payment the server has started.
  Future<void> buy(PaymentStore next, {required String paymentId}) async {
    final productId = next.storeProductId;
    if (_open.values.any((open) => open.productId == productId)) {
      // The user has already paid for this one.
      _tell(productId, ApplePurchaseStage.onTheWay);
      await sendAgain();
      return;
    }
    _paymentIds[productId] = paymentId;
    try {
      await _store.buy(productId: productId, accountToken: next.accountToken);
    } on PurchaseStillOpen {
      _tell(productId, ApplePurchaseStage.notConfirmed);
    } catch (e) {
      debugPrint('[ApplePurchases] Could not buy: $e');
      _tell(productId, ApplePurchaseStage.failed);
    }
  }

  /// Sends the purchases the server has not confirmed. `false` when there are
  /// none.
  Future<bool> sendAgain() async {
    final open = [..._open.values];
    for (final purchase in open) {
      await _send(purchase);
    }
    return open.isNotEmpty;
  }

  Future<void> _onPurchase(StorePurchase purchase) async {
    switch (purchase.status) {
      case StorePurchaseStatus.waitingForApproval:
        _tell(purchase.productId, ApplePurchaseStage.waitingForApproval);
      case StorePurchaseStatus.cancelled:
        _tell(purchase.productId, ApplePurchaseStage.cancelled);
      case StorePurchaseStatus.failed:
        _tell(purchase.productId, ApplePurchaseStage.failed);
      case StorePurchaseStatus.purchased:
        if (_finished.contains(purchase.id)) return _finish(purchase);
        if (_open.containsKey(purchase.id)) return;
        _open[purchase.id] = purchase;
        _tell(purchase.productId, ApplePurchaseStage.sending);
        await _send(purchase);
    }
  }

  Future<void> _send(StorePurchase purchase) async {
    if (_auth.state is! Authenticated || !_sending.add(purchase.id)) return;
    final result = await _repository.sendAppleTransaction(
      purchase.signedTransaction,
      paymentId: _paymentIds[purchase.productId],
    );
    _sending.remove(purchase.id);
    await result.match(
      (failure) async {
        final wait = _mayWorkLater(failure);
        if (!wait) _refused.add(purchase.id);
        _tell(
          purchase.productId,
          wait ? ApplePurchaseStage.onTheWay : ApplePurchaseStage.notConfirmed,
        );
      },
      (status) async {
        if (status != CheckoutStatus.completed) {
          if (status == CheckoutStatus.failed) _refused.add(purchase.id);
          _tell(purchase.productId, ApplePurchaseStage.notConfirmed);
          return;
        }
        _open.remove(purchase.id);
        _finished.add(purchase.id);
        _paymentIds.remove(purchase.productId);
        // Only now: an unfinished purchase comes back after the next launch,
        // a finished one never does.
        await _finish(purchase);
        _tell(purchase.productId, ApplePurchaseStage.completed);
      },
    );
    _retryIfNeeded();
  }

  /// No answer, or one that is not about this purchase.
  static bool _mayWorkLater(FuelFailure failure) {
    final code = failure.statusCode;
    return code == null ||
        code >= 500 ||
        const {401, 408, 425, 429}.contains(code);
  }

  bool get _hasSomethingToRetry =>
      _open.keys.any((id) => !_refused.contains(id));

  void _retryIfNeeded() {
    if (!_hasSomethingToRetry) {
      _retries?.dispose();
      _retries = null;
      return;
    }
    if (_retries != null) return;
    _retries = BackoffPoller(
      delays: _retryDelays,
      poll: () async {
        for (final purchase in [..._open.values]) {
          if (!_refused.contains(purchase.id)) await _send(purchase);
        }
        return !_hasSomethingToRetry;
      },
    )..start();
  }

  Future<void> _finish(StorePurchase purchase) async {
    try {
      await _store.finish(purchase);
    } catch (e) {
      // It comes back after the next launch, and the server gives the same
      // answer for it.
      debugPrint('[ApplePurchases] Could not finish: $e');
    }
  }

  void _tell(String productId, ApplePurchaseStage stage) =>
      _updates.add(ApplePurchaseUpdate(productId, stage));

  @disposeMethod
  Future<void> dispose() async {
    _retries?.dispose();
    await _purchases?.cancel();
    await _signIns?.cancel();
    await _updates.close();
  }
}
