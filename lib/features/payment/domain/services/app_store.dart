/// What the App Store says about one purchase.
enum StorePurchaseStatus {
  /// A parent has to approve it first.
  waitingForApproval,

  /// Paid. It stays open until [AppStore.finish].
  purchased,
  cancelled,
  failed,
}

class StorePurchase {
  const StorePurchase({
    required this.id,
    required this.productId,
    required this.status,
    this.signedTransaction = '',
    this.details,
  });

  /// Apple's transaction id. Empty while nothing is paid.
  final String id;
  final String productId;
  final StorePurchaseStatus status;

  /// Apple's proof of the payment. Only the server can check it.
  final String signedTransaction;

  /// What the store needs back in [AppStore.finish].
  final Object? details;
}

/// The last purchase of this product is paid and not finished yet, so Apple
/// doesn't sell another one.
class PurchaseStillOpen implements Exception {
  const PurchaseStillOpen();
}

/// The App Store, which sells the minutes on iPhone. On other phones
/// [isHere] is `false` and nothing else may be called.
abstract interface class AppStore {
  bool get isHere;

  /// The prices of [productIds] as Apple writes them, with the currency.
  /// A product that Apple doesn't sell is missing. Throws when Apple can't be
  /// asked.
  Future<Map<String, String>> prices(Set<String> productIds);

  /// Opens Apple's payment sheet. The result comes through [purchases].
  /// Throws [PurchaseStillOpen], or another error when the sheet can't open.
  Future<void> buy({required String productId, required String accountToken});

  /// Every change of a purchase, also of one that was interrupted earlier:
  /// it arrives again after the next launch until it is finished.
  Stream<StorePurchase> get purchases;

  /// The minutes were delivered, so Apple may forget the purchase.
  Future<void> finish(StorePurchase purchase);
}
