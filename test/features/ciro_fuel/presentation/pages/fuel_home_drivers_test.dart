import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/person.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/fuel_home_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/fuel_home_page.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/driver_tile.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/family_role.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/money.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/bloc/parent_wallet_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../fuel_ui_test_helpers.dart';

class _MockHome extends MockCubit<FuelHomeState> implements FuelHomeCubit {}

class _MockWallet extends MockCubit<ParentWalletState>
    implements ParentWalletCubit {}

/// The owner home's drivers row (design/screens.md §8, R-11).
void main() {
  setUpAll(initUiTests);

  late _MockHome cubit;
  late _MockWallet wallet;

  setUp(() {
    cubit = _MockHome();
    wallet = _MockWallet();
    when(() => cubit.close()).thenAnswer((_) async {});
    when(() => cubit.refreshCars()).thenAnswer((_) async {});
    when(() => cubit.load()).thenAnswer((_) async {});
  });

  Car car(String id, List<String> drivers, OwnershipCategory category) => Car(
    id: id,
    ownerId: 'o1',
    relation: CarRelation.owner,
    brand: 'Toyota',
    model: 'Camry $id',
    licensePlate: 'ABD123$id',
    vehicleCategory: VehicleCategory.sedan,
    hasTag: true,
    driverIds: drivers,
    ownershipCategory: category,
    updatedAt: DateTime.utc(2026, 5, 1),
  );

  Future<void> pump(
    WidgetTester tester,
    FuelHomeState state, {
    Locale locale = const Locale('en'),
  }) async {
    stub(cubit, state);
    stub(
      wallet,
      ParentWalletState(
        loaded: true,
        wallet: ParentWallet(accountId: 'a', balance: const Money(125050)),
      ),
    );
    await pumpUi(
      tester,
      const FuelHomePage(),
      providers: [
        BlocProvider<FuelHomeCubit>.value(value: cubit),
        BlocProvider<ParentWalletCubit>.value(value: wallet),
      ],
      locale: locale,
      textScale: 2,
    );
  }

  final withDrivers = FuelHomeState(
    loading: false,
    carsLoaded: true,
    cars: [
      car('1', ['d1', 'd2'], OwnershipCategory.family),
      car('2', ['d2'], OwnershipCategory.business),
    ],
    sentPending: 1,
    people: const {'d1': Person(id: 'd1', name: 'Sara')},
  );

  for (final locale in kLocales) {
    testWidgets(
      'one card per driver with their categories (${locale.languageCode})',
      (tester) async {
        await pump(tester, withDrivers, locale: locale);
        await reveal(tester, find.byKey(const ValueKey('home-driver-d2')));
        expect(find.byKey(const ValueKey('drivers-section')), findsOneWidget);
        expect(find.byKey(const ValueKey('drivers-row')), findsOneWidget);
        expect(find.byKey(const ValueKey('home-driver-d1')), findsOneWidget);
        expect(find.byKey(const ValueKey('home-driver-d2')), findsOneWidget);
        expect(find.text('Sara'), findsOneWidget);
        // d1 drives a family car, d2 both: three chips.
        expect(find.byType(CategoryChip), findsNWidgets(3));
        expectNoRawFuelKeys(tester);
        expectNoOverflow(tester);
        expectDirection(tester, locale);
      },
    );
  }

  testWidgets('a driver with no cached name still shows', (tester) async {
    await pump(tester, withDrivers);
    await reveal(tester, find.byKey(const ValueKey('home-driver-d2')));
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('home-driver-d2')),
        matching: find.text(tr(const Locale('en'), 'fuel.drivers.unknown')),
      ),
      findsOneWidget,
    );
  });

  testWidgets('no drivers and no open invitation: no drivers row', (
    tester,
  ) async {
    await pump(
      tester,
      FuelHomeState(
        loading: false,
        carsLoaded: true,
        cars: [car('1', const [], OwnershipCategory.private)],
      ),
    );
    expect(find.byKey(const ValueKey('drivers-section')), findsNothing);
  });
}
