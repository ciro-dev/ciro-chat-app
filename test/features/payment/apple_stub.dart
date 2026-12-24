import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/features/auth/presentation/bloc/auth_cubit.dart';
import 'package:ciro_chat_app/features/payment/domain/services/app_store.dart';
import 'package:ciro_chat_app/features/payment/presentation/bloc/apple_purchases.dart';
import 'package:mocktail/mocktail.dart';

class MockApplePurchases extends Mock implements ApplePurchases {}

class MockAuthCubit extends MockCubit<AuthState> implements AuthCubit {}

/// Plays Apple's part.
class FakeAppStore implements AppStore {
  FakeAppStore({this.isHere = true});

  @override
  final bool isHere;

  final _purchases = StreamController<StorePurchase>.broadcast(sync: true);
  Map<String, String> sells = {};
  Object? failure;
  final bought = <String>[];
  final finished = <String>[];

  bool get isListenedTo => _purchases.hasListener;

  void report(
    StorePurchaseStatus status, {
    String id = '1',
    String productId = 'apple.180',
  }) => _purchases.add(
    StorePurchase(
      id: status == StorePurchaseStatus.purchased ? id : '',
      productId: productId,
      status: status,
      signedTransaction: 'signed-$id',
    ),
  );

  @override
  Stream<StorePurchase> get purchases => _purchases.stream;

  @override
  Future<Map<String, String>> prices(Set<String> productIds) async {
    if (failure != null) throw failure!;
    return {
      for (final id in productIds)
        if (sells[id] case final price?) id: price,
    };
  }

  @override
  Future<void> buy({
    required String productId,
    required String accountToken,
  }) async {
    if (failure != null) throw failure!;
    bought.add('$productId for $accountToken');
  }

  @override
  Future<void> finish(StorePurchase purchase) async =>
      finished.add(purchase.id);
}
