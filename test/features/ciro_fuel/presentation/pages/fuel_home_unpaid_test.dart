import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/fuel_home_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/fuel_home_page.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/money.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/family_role.dart';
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

  final car = Car(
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

  FuelHomeState state(int unpaid) => FuelHomeState(
    loading: false,
    carsLoaded: true,
    cars: [car],
    unpaid: [
      for (var n = 1; n <= unpaid; n++)
        item(
          t: tx(
            id: 'u$n',
            status: PaymentStatus.failed,
            reason: PaymentFailureReason.insufficientBalance,
          ),
        ),
    ],
  );

  Future<void> pump(
    WidgetTester tester,
    FuelHomeState s, {
    Locale locale = const Locale('en'),
  }) async {
    stub(cubit, s);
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
        '/wallet/fuel/top-up': (_) => const Scaffold(body: Text('TOP UP')),
        '/wallet/fuel/transactions/:id': (_) =>
            const Scaffold(body: Text('ONE TX')),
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

  for (final locale in kLocales) {
    testWidgets('banner with Top up in ${locale.languageCode}', (tester) async {
      await pump(tester, state(1), locale: locale);
      expect(find.byKey(const ValueKey('unpaid-banner')), findsOneWidget);
      expect(find.byKey(const ValueKey('unpaid-top-up')), findsOneWidget);
      expectNoRawFuelKeys(tester);
      expectNoOverflow(tester);
      expectDirection(tester, locale);
    });
  }

  testWidgets('no banner when no payment failed', (tester) async {
    await pump(tester, state(0));
    expect(find.byKey(const ValueKey('unpaid-banner')), findsNothing);
  });

  testWidgets('one fueling names the car', (tester) async {
    await pump(tester, state(1));
    expect(
      find.descendant(
        of: find.byKey(const ValueKey('unpaid-banner')),
        matching: find.textContaining('Toyota Camry'),
      ),
      findsOneWidget,
    );
  });

  testWidgets('several fuelings are counted', (tester) async {
    await pump(tester, state(3));
    expect(find.textContaining('3 fueling payments'), findsOneWidget);
  });

  testWidgets('Top up opens the top-up page', (tester) async {
    await pump(tester, state(1));
    await tester.tap(find.byKey(const ValueKey('unpaid-top-up')));
    await go(tester);
    expect(find.text('TOP UP'), findsOneWidget);
  });

  testWidgets('View opens the failed transaction', (tester) async {
    await pump(tester, state(2));
    await tester.tap(find.byKey(const ValueKey('unpaid-view')));
    await go(tester);
    expect(find.text('ONE TX'), findsOneWidget);
  });

  testWidgets('dismiss asks the cubit to hide it', (tester) async {
    when(() => cubit.dismissUnpaid()).thenReturn(null);
    await pump(tester, state(1));
    await tester.tap(find.byKey(const ValueKey('unpaid-dismiss')));
    verify(() => cubit.dismissUnpaid()).called(1);
  });
}
