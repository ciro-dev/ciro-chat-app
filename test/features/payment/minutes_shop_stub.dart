import 'package:ciro_chat_app/core/di/injection.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/payment/domain/entities/minutes_package.dart';
import 'package:ciro_chat_app/features/payment/domain/repositories/minutes_repository.dart';
import 'package:ciro_chat_app/features/payment/presentation/bloc/minutes_shop.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class MockMinutesRepository extends Mock implements MinutesRepository {}

const kMinutesPackages = [
  MinutesPackage(packageId: 'p60', minutes: 60, priceHalalas: 1900),
  MinutesPackage(packageId: 'p180', minutes: 180, priceHalalas: 4950),
  MinutesPackage(packageId: 'p600', minutes: 600, priceHalalas: 129900),
];

/// Puts a [MinutesShop] that sells [packages] in the service locator, for
/// screens with a `BuyMinutesLink`. Nothing is for sale by default, as in
/// production before there is a payment provider.
MinutesShop registerMinutesShop([List<MinutesPackage> packages = const []]) {
  final repository = MockMinutesRepository();
  when(
    repository.packages,
  ).thenAnswer((_) async => right<FuelFailure, List<MinutesPackage>>(packages));
  final shop = MinutesShop(repository);
  if (getIt.isRegistered<MinutesShop>()) getIt.unregister<MinutesShop>();
  getIt.registerSingleton<MinutesShop>(shop);
  addTearDown(() async {
    if (getIt.isRegistered<MinutesShop>()) getIt.unregister<MinutesShop>();
    await shop.close();
  });
  return shop;
}
