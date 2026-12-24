import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:injectable/injectable.dart';

import '../../domain/services/app_store.dart';

/// [AppStore] on top of StoreKit 2, which every iPhone this app runs on has.
@LazySingleton(as: AppStore)
class AppStoreImpl implements AppStore {
  AppStoreImpl();

  @visibleForTesting
  AppStoreImpl.withStore(InAppPurchase store) : _given = store;

  InAppPurchase? _given;

  /// Not touched on Android, where it would connect to Google Play.
  InAppPurchase get _store => _given ??= InAppPurchase.instance;

  final _products = <String, ProductDetails>{};

  @override
  bool get isHere => !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS;

  @override
  Future<Map<String, String>> prices(Set<String> productIds) async {
    // Purchases can be off for this phone, for example for a child.
    if (productIds.isEmpty || !await _store.isAvailable()) return const {};
    final answer = await _store.queryProductDetails(productIds);
    final error = answer.error;
    if (error != null) throw StateError('${error.code}: ${error.message}');
    for (final product in answer.productDetails) {
      _products[product.id] = product;
    }
    return {
      for (final product in answer.productDetails) product.id: product.price,
    };
  }

  @override
  Future<void> buy({
    required String productId,
    required String accountToken,
  }) async {
    if (!_products.containsKey(productId)) await prices({productId});
    final product = _products[productId];
    if (product == null) throw StateError('Apple does not sell $productId');
    try {
      await _store.buyConsumable(
        purchaseParam: PurchaseParam(
          productDetails: product,
          // StoreKit calls it `appAccountToken`.
          applicationUserName: accountToken,
        ),
      );
    } on PlatformException catch (e) {
      if (e.code == 'storekit_duplicate_product_object') {
        throw const PurchaseStillOpen();
      }
      rethrow;
    }
  }

  @override
  Stream<StorePurchase> get purchases => _store.purchaseStream.expand(
    (purchases) => purchases.map(
      (purchase) => StorePurchase(
        id: purchase.purchaseID ?? '',
        productId: purchase.productID,
        status: switch (purchase.status) {
          PurchaseStatus.pending => StorePurchaseStatus.waitingForApproval,
          PurchaseStatus.purchased ||
          PurchaseStatus.restored => StorePurchaseStatus.purchased,
          PurchaseStatus.canceled => StorePurchaseStatus.cancelled,
          PurchaseStatus.error => StorePurchaseStatus.failed,
        },
        signedTransaction: purchase.verificationData.serverVerificationData,
        details: purchase,
      ),
    ),
  );

  @override
  Future<void> finish(StorePurchase purchase) =>
      _store.completePurchase(purchase.details! as PurchaseDetails);
}
