import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/person.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/fuel_home_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/fuel_home_page.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/fuel_assets.dart';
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

/// Fuel home's owner and driver sides (FR-002, FR-075, design R-17): owned
/// and driven cars never share a side.
void main() {
  setUpAll(() {
    initUiTests();
    registerFallbackValue(FuelHomeSide.owner);
  });

  late _MockHome cubit;
  late _MockWallet wallet;

  setUp(() {
    cubit = _MockHome();
    wallet = _MockWallet();
    when(() => cubit.close()).thenAnswer((_) async {});
    when(() => cubit.refreshCars()).thenAnswer((_) async {});
    when(() => cubit.load()).thenAnswer((_) async {});
    when(() => cubit.selectSide(any())).thenReturn(null);
  });

  final owned = Car(
    id: 'own1',
    ownerId: 'me',
    relation: CarRelation.owner,
    brand: 'Toyota',
    model: 'Land Cruiser',
    licensePlate: 'RSK1234',
    vehicleCategory: VehicleCategory.suv,
    hasTag: true,
    updatedAt: DateTime.utc(2026, 5, 1),
  );

  Car driven(String id) => Car(
    id: id,
    ownerId: 'o9',
    relation: CarRelation.driver,
    owner: const Person(id: 'o9', name: 'Fahad'),
    brand: 'Toyota',
    model: 'Camry $id',
    licensePlate: 'RBD427$id',
    vehicleCategory: VehicleCategory.sedan,
    fuelType: FuelType.gasoline95,
    hasTag: true,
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

  const switchKey = ValueKey('home-side-switch');
  const drivingKey = ValueKey('driving-section');
  const carsKey = ValueKey('cars-section');
  const walletKey = ValueKey('month-spent');

  testWidgets('owner only: no switch and no driving section', (tester) async {
    await pump(
      tester,
      FuelHomeState(loading: false, carsLoaded: true, cars: [owned]),
    );
    expect(find.byKey(switchKey), findsNothing);
    expect(find.byKey(drivingKey), findsNothing);
    expect(find.byKey(const ValueKey('invitations-entry')), findsNothing);
    expect(find.byKey(walletKey), findsOneWidget);
    expect(find.byKey(const ValueKey('wallet-card')), findsOneWidget);
    expect(find.byKey(const ValueKey('home-avatar')), findsOneWidget);
    await reveal(tester, find.byKey(carsKey));
    expect(
      find.text(tr(const Locale('en'), 'fuel.home.my_cars')),
      findsOneWidget,
    );
  });

  testWidgets('driver only: no switch, no wallet, no Vehicles', (tester) async {
    await pump(
      tester,
      FuelHomeState(
        loading: false,
        carsLoaded: true,
        drivingCars: [driven('1')],
      ),
    );
    expect(find.byKey(switchKey), findsNothing);
    expect(find.byKey(walletKey), findsNothing);
    expect(find.byKey(const ValueKey('wallet-card')), findsNothing);
    expect(find.byKey(const ValueKey('home-avatar')), findsOneWidget);
    expect(find.byKey(carsKey), findsNothing);
    await reveal(tester, find.byKey(drivingKey));
    expect(find.byKey(drivingKey), findsOneWidget);
  });

  for (final locale in kLocales) {
    testWidgets('both: the owner side holds only owned cars '
        '(${locale.languageCode})', (tester) async {
      await pump(
        tester,
        FuelHomeState(
          loading: false,
          carsLoaded: true,
          cars: [owned],
          drivingCars: [driven('1')],
          pendingInvitations: 1,
        ),
        locale: locale,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('side-owner')),
          matching: findSvg(FuelAssets.car),
        ),
        findsOneWidget,
      );
      expect(find.byKey(switchKey), findsOneWidget);
      await reveal(tester, find.byKey(carsKey));
      expect(find.byKey(drivingKey), findsNothing);
      expect(find.byKey(const ValueKey('invitations-entry')), findsNothing);
      expectNoRawFuelKeys(tester);
      expectNoOverflow(tester);
      expectDirection(tester, locale);
    });

    testWidgets('both, driver picked: only driven cars and invitations '
        '(${locale.languageCode})', (tester) async {
      await pump(
        tester,
        FuelHomeState(
          loading: false,
          carsLoaded: true,
          cars: [owned],
          drivingCars: [driven('1')],
          pendingInvitations: 1,
          pickedSide: FuelHomeSide.driver,
        ),
        locale: locale,
      );
      expect(find.byKey(switchKey), findsOneWidget);
      expect(find.byKey(walletKey), findsNothing);
      expect(find.byKey(carsKey), findsNothing);
      await reveal(tester, find.byKey(const ValueKey('invitations-entry')));
      expect(find.byKey(drivingKey), findsOneWidget);
      expect(find.byKey(const ValueKey('driving-hero-1')), findsOneWidget);
      expectNoRawFuelKeys(tester);
      expectNoOverflow(tester);
      expectDirection(tester, locale);
    });
  }

  testWidgets('one driven car: the hero card with the owner name', (
    tester,
  ) async {
    await pump(
      tester,
      FuelHomeState(
        loading: false,
        carsLoaded: true,
        drivingCars: [driven('1')],
      ),
    );
    await reveal(tester, find.byKey(const ValueKey('hero-owner')));
    expect(find.byKey(const ValueKey('driving-hero-1')), findsOneWidget);
    expect(
      find.text(
        tr(const Locale('en'), 'fuel.home.owned_by', args: {'name': 'Fahad'}),
      ),
      findsOneWidget,
    );
  });

  testWidgets('several driven cars: side-scrolling cards', (tester) async {
    await pump(
      tester,
      FuelHomeState(
        loading: false,
        carsLoaded: true,
        drivingCars: [driven('1'), driven('2')],
      ),
    );
    await reveal(tester, find.byKey(drivingKey));
    expect(find.byKey(const ValueKey('driving-hero-1')), findsNothing);
    expect(find.text('Toyota Camry 1'), findsOneWidget);
  });

  testWidgets('invitations only: the empty text above the entry', (
    tester,
  ) async {
    await pump(
      tester,
      const FuelHomeState(
        loading: false,
        carsLoaded: true,
        pendingInvitations: 2,
      ),
    );
    await reveal(tester, find.byKey(const ValueKey('invitations-entry')));
    expect(find.byKey(const ValueKey('driving-empty')), findsOneWidget);
  });

  testWidgets('tapping Driver asks the cubit for the driver side', (
    tester,
  ) async {
    await pump(
      tester,
      FuelHomeState(
        loading: false,
        carsLoaded: true,
        cars: [owned],
        drivingCars: [driven('1')],
      ),
    );
    await tester.tap(find.byKey(const ValueKey('side-driver')));
    verify(() => cubit.selectSide(FuelHomeSide.driver)).called(1);
  });
}
