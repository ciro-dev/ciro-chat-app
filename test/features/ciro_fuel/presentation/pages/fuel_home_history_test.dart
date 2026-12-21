import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_transaction.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/fuel_home_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/fuel_home_page.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/family_role.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/money.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/bloc/parent_wallet_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../fake_transactions_repository.dart';
import '../fuel_ui_test_helpers.dart';

class _MockHome extends MockCubit<FuelHomeState> implements FuelHomeCubit {}

class _MockWallet extends MockCubit<ParentWalletState>
    implements ParentWalletCubit {}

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
      extraRoutes: {
        '/wallet/fuel/transactions': (_) =>
            const Scaffold(body: Text('HISTORY')),
        '/wallet/fuel/transactions/:id': (_) =>
            const Scaffold(body: Text('ONE TX')),
        '/wallet/fuel/prices': (_) => const Scaffold(body: Text('PRICES')),
        '/wallet/fuel/stations': (_) => const Scaffold(body: Text('STATIONS')),
      },
      locale: locale,
      textScale: 2,
      height: 3600,
    );
  }

  Future<void> go(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  final myCar = Car(
    id: 'c1',
    ownerId: 'o1',
    relation: CarRelation.owner,
    brand: 'Toyota',
    model: 'Camry',
    licensePlate: 'ABD1234',
    vehicleCategory: VehicleCategory.sedan,
    hasTag: true,
    updatedAt: DateTime.utc(2026, 5, 1),
  );

  FuelHomeState owner({
    MonthlyTotals monthly = const MonthlyTotals(),
    List<int> recent = const [],
  }) => FuelHomeState(
    loading: false,
    carsLoaded: true,
    cars: [myCar],
    monthly: monthly,
    recent: [for (final n in recent) item(t: tx(id: 't$n'))],
  );

  for (final locale in kLocales) {
    testWidgets('totals and recent fuelings in ${locale.languageCode}', (
      tester,
    ) async {
      await pump(
        tester,
        owner(
          monthly: const MonthlyTotals(spentHalalas: 15050, litersMl: 60250),
          recent: [1, 2, 3],
        ),
        locale: locale,
      );
      expect(find.byKey(const ValueKey('spending-section')), findsOneWidget);
      // Masked until the eye is tapped (PU-092).
      await tester.tap(find.byKey(const ValueKey('balance-toggle')));
      await tester.pump();
      expect(find.byKey(const ValueKey('month-spent')), findsOneWidget);
      expect(find.byKey(const ValueKey('month-liters')), findsOneWidget);
      expect(find.textContaining('60.25'), findsOneWidget);
      for (final n in [1, 2, 3]) {
        expect(find.byKey(ValueKey('tx-tile-t$n')), findsOneWidget);
      }
      expectNoRawFuelKeys(tester);
      expectNoOverflow(tester);
      expectDirection(tester, locale);
    });
  }

  testWidgets('shows 150.50 for 15050 halalas', (tester) async {
    await pump(
      tester,
      owner(monthly: const MonthlyTotals(spentHalalas: 15050, litersMl: 60250)),
    );
    await tester.tap(find.byKey(const ValueKey('balance-toggle')));
    await tester.pump();
    expect(find.textContaining('150.50'), findsOneWidget);
  });

  testWidgets('no fueling yet: zero totals and a plain note', (tester) async {
    await pump(tester, owner());
    expect(find.byKey(const ValueKey('recent-empty')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('balance-toggle')));
    await tester.pump();
    expect(find.textContaining('0.00'), findsWidgets);
  });

  testWidgets('a row opens its detail and See all opens the history', (
    tester,
  ) async {
    await pump(tester, owner(recent: [1]));
    await tester.tap(find.byKey(const ValueKey('tx-tile-t1')));
    await go(tester);
    expect(find.text('ONE TX'), findsOneWidget);
  });

  testWidgets('See all opens the history', (tester) async {
    await pump(tester, owner(recent: [1]));
    await tester.ensureVisible(find.byKey(const ValueKey('see-history')));
    await tester.tap(find.byKey(const ValueKey('see-history')));
    await go(tester);
    expect(find.text('HISTORY'), findsOneWidget);
  });

  testWidgets('a driver with no car of their own sees no spending', (
    tester,
  ) async {
    await pump(tester, const FuelHomeState(loading: false, carsLoaded: true));
    expect(find.byKey(const ValueKey('spending-section')), findsNothing);
  });

  testWidgets('prices and stations open for anyone', (tester) async {
    await pump(tester, const FuelHomeState(loading: false, carsLoaded: true));
    await tester.ensureVisible(find.byKey(const ValueKey('open-prices')));
    await tester.tap(find.byKey(const ValueKey('open-prices')));
    await go(tester);
    expect(find.text('PRICES'), findsOneWidget);
  });

  testWidgets('stations open from home', (tester) async {
    await pump(tester, const FuelHomeState(loading: false, carsLoaded: true));
    await tester.ensureVisible(find.byKey(const ValueKey('open-stations')));
    await tester.tap(find.byKey(const ValueKey('open-stations')));
    await go(tester);
    expect(find.text('STATIONS'), findsOneWidget);
  });
}
