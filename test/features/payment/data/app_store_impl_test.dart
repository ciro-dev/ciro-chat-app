import 'package:ciro_chat_app/features/payment/data/services/app_store_impl.dart';
import 'package:ciro_chat_app/features/payment/domain/services/app_store.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:in_app_purchase/in_app_purchase.dart';
import 'package:mocktail/mocktail.dart';

class _MockInAppPurchase extends Mock implements InAppPurchase {}

void main() {
  late _MockInAppPurchase apple;
  late AppStoreImpl store;

  final product = ProductDetails(
    id: 'apple.180',
    title: '180',
    description: '',
    price: '٤٩٫٩٩ ر.س.',
    rawPrice: 49.99,
    currencyCode: 'SAR',
  );

  setUpAll(() {
    registerFallbackValue(<String>{});
    registerFallbackValue(PurchaseParam(productDetails: product));
  });

  setUp(() {
    apple = _MockInAppPurchase();
    store = AppStoreImpl.withStore(apple);
    when(apple.isAvailable).thenAnswer((_) async => true);
    when(() => apple.queryProductDetails(any())).thenAnswer(
      (_) async => ProductDetailsResponse(
        productDetails: [product],
        notFoundIDs: ['apple.60'],
      ),
    );
    when(
      () => apple.buyConsumable(purchaseParam: any(named: 'purchaseParam')),
    ).thenAnswer((_) async => true);
  });

  test('is only on iPhone', () {
    addTearDown(() => debugDefaultTargetPlatformOverride = null);
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    expect(store.isHere, isFalse);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    expect(store.isHere, isTrue);
  });

  test("gives Apple's own price, without what Apple does not sell", () async {
    expect(await store.prices({'apple.180', 'apple.60'}), {
      'apple.180': '٤٩٫٩٩ ر.س.',
    });
  });

  test(
    'sells nothing when purchases are off, fails when Apple is away',
    () async {
      when(apple.isAvailable).thenAnswer((_) async => false);
      expect(await store.prices({'apple.180'}), isEmpty);
      verifyNever(() => apple.queryProductDetails(any()));

      when(apple.isAvailable).thenAnswer((_) async => true);
      when(() => apple.queryProductDetails(any())).thenAnswer(
        (_) async => ProductDetailsResponse(
          productDetails: [],
          notFoundIDs: [],
          error: IAPError(source: 'app_store', code: 'x', message: 'away'),
        ),
      );
      await expectLater(store.prices({'apple.180'}), throwsStateError);
    },
  );

  test('buys a consumable with the account token', () async {
    await store.buy(productId: 'apple.180', accountToken: 'token');
    final param =
        verify(
              () => apple.buyConsumable(
                purchaseParam: captureAny(named: 'purchaseParam'),
              ),
            ).captured.single
            as PurchaseParam;
    expect(param.applicationUserName, 'token');
    expect(param.productDetails.id, 'apple.180');
  });

  test('tells an open purchase from other errors', () async {
    void fail(String code) => when(
      () => apple.buyConsumable(purchaseParam: any(named: 'purchaseParam')),
    ).thenThrow(PlatformException(code: code));
    fail('storekit_duplicate_product_object');
    await expectLater(
      store.buy(productId: 'apple.180', accountToken: 't'),
      throwsA(isA<PurchaseStillOpen>()),
    );
    fail('storekit2_failed_to_fetch_product');
    await expectLater(
      store.buy(productId: 'apple.180', accountToken: 't'),
      throwsA(isA<PlatformException>()),
    );
    await expectLater(
      store.buy(productId: 'apple.999', accountToken: 't'),
      throwsStateError,
    );
  });

  test('passes every purchase on with its signed transaction', () async {
    PurchaseDetails details(PurchaseStatus status, String? id) =>
        PurchaseDetails(
          purchaseID: id,
          productID: 'apple.180',
          verificationData: PurchaseVerificationData(
            localVerificationData: '{}',
            serverVerificationData: 'jws',
            source: 'app_store',
          ),
          transactionDate: null,
          status: status,
        );
    final paid = details(PurchaseStatus.purchased, '42');
    when(() => apple.purchaseStream).thenAnswer(
      (_) => Stream.fromIterable([
        [paid, details(PurchaseStatus.pending, null)],
        [details(PurchaseStatus.canceled, null)],
      ]),
    );
    final purchases = await store.purchases.toList();
    expect(purchases.map((p) => (p.id, p.productId, p.status)), [
      ('42', 'apple.180', StorePurchaseStatus.purchased),
      ('', 'apple.180', StorePurchaseStatus.waitingForApproval),
      ('', 'apple.180', StorePurchaseStatus.cancelled),
    ]);
    expect(purchases.first.signedTransaction, 'jws');

    registerFallbackValue(paid);
    when(() => apple.completePurchase(any())).thenAnswer((_) async {});
    await store.finish(purchases.first);
    verify(() => apple.completePurchase(paid)).called(1);
  });
}
