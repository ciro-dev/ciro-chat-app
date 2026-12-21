import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_transaction.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/fuel_home_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/fuel_home_page.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/fuel_assets.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/fuel_logo.dart';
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

  Car car(String id, {bool tag = true}) => Car(
    id: id,
    ownerId: 'o1',
    relation: CarRelation.owner,
    brand: 'Toyota',
    model: 'Camry $id',
    licensePlate: 'ABD123$id',
    vehicleCategory: VehicleCategory.sedan,
    hasTag: tag,
    updatedAt: DateTime.utc(2026, 5, 1),
  );

  Future<void> pump(
    WidgetTester tester,
    FuelHomeState state, {
    ParentWalletState? walletState,
    Locale locale = const Locale('en'),
    double textScale = 2,
  }) async {
    stub(cubit, state);
    stub(
      wallet,
      walletState ??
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
        '/wallet/fuel/cars/new': (_) => const Scaffold(body: Text('NEW CAR')),
        '/wallet/fuel/cars/1': (_) => const Scaffold(body: Text('CAR 1')),
        '/wallet/fuel/top-up': (_) => const Scaffold(body: Text('TOP UP')),
      },
      locale: locale,
      textScale: textScale,
    );
  }

  Future<void> go(WidgetTester tester) async {
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
  }

  for (final locale in kLocales) {
    group(locale.languageCode, () {
      testWidgets('empty: explains Ciro Fuel and offers Add car', (
        tester,
      ) async {
        await pump(
          tester,
          const FuelHomeState(loading: false, carsLoaded: true),
          locale: locale,
        );
        expect(find.byKey(const ValueKey('cars-empty')), findsOneWidget);
        expect(find.byKey(const ValueKey('empty-add-car')), findsOneWidget);
        expectNoRawFuelKeys(tester);
        expectNoOverflow(tester);
        expectDirection(tester, locale);
      });

      testWidgets(
        'populated: one tile per car, a no-tag badge only where needed',
        (tester) async {
          await pump(
            tester,
            FuelHomeState(
              loading: false,
              carsLoaded: true,
              cars: [car('1'), car('2', tag: false)],
            ),
            locale: locale,
          );
          await reveal(tester, find.byKey(const ValueKey('car-tile-2')));
          expect(find.byKey(const ValueKey('car-tile-1')), findsOneWidget);
          expect(find.byKey(const ValueKey('car-tile-2')), findsOneWidget);
          expect(find.byKey(const ValueKey('no-tag-1')), findsNothing);
          expect(find.byKey(const ValueKey('no-tag-2')), findsOneWidget);
          expectNoRawFuelKeys(tester);
          expectNoOverflow(tester);
        },
      );

      testWidgets('offline: the cached cars with "last updated"', (
        tester,
      ) async {
        await pump(
          tester,
          FuelHomeState(
            loading: false,
            carsLoaded: true,
            cars: [car('1')],
            carsError: FuelErrorCode.offline,
            carsSyncedAt: DateTime.now().subtract(const Duration(minutes: 5)),
          ),
          locale: locale,
        );
        await reveal(tester, find.byKey(const ValueKey('car-tile-1')));
        expect(find.byKey(const ValueKey('cars-last-updated')), findsOneWidget);
        expect(find.byKey(const ValueKey('car-tile-1')), findsOneWidget);
        expect(find.byKey(const ValueKey('cars-error')), findsNothing);
        expectNoOverflow(tester);
      });

      testWidgets('error with nothing cached: a message and Retry', (
        tester,
      ) async {
        await pump(
          tester,
          const FuelHomeState(
            loading: false,
            carsLoaded: true,
            carsError: FuelErrorCode.unknown,
          ),
          locale: locale,
        );
        expect(find.byKey(const ValueKey('cars-error')), findsOneWidget);
        await reveal(tester, find.byKey(const ValueKey('cars-retry')));
        await tester.tap(find.byKey(const ValueKey('cars-retry')));
        verify(() => cubit.refreshCars()).called(1);
        expectNoRawFuelKeys(tester);
        expectNoOverflow(tester);
      });
    });
  }

  group('the prototype\'s top bar and wallet card (PU-090–PU-093)', () {
    const en = Locale('en');
    final withMonth = FuelHomeState(
      loading: false,
      carsLoaded: true,
      cars: [car('1')],
      monthly: const MonthlyTotals(spentHalalas: 15050, litersMl: 60250),
    );

    String textOf(WidgetTester tester, Key key) {
      final text = tester.widget<Text>(
        find.descendant(of: find.byKey(key), matching: find.byType(Text)).first,
      );
      return text.data ?? text.textSpan!.toPlainText();
    }

    testWidgets('the logo is centered; the avatar ring holds the person icon', (
      tester,
    ) async {
      await pump(tester, withMonth, textScale: 1);
      final bar = find.byKey(const ValueKey('home-top-bar'));
      final logo = find.descendant(of: bar, matching: find.byType(FuelLogo));
      expect(logo, findsOneWidget);
      expect(tester.widget<FuelLogo>(logo).height, 30);
      expect(
        tester.getCenter(logo).dx,
        moreOrLessEquals(tester.getCenter(bar).dx, epsilon: 1),
      );
      final avatar = find.byKey(const ValueKey('home-avatar'));
      expect(find.descendant(of: bar, matching: avatar), findsOneWidget);
      expect(tester.getSize(avatar), const Size(40, 40));
      expect(
        find.descendant(
          of: avatar,
          matching: find.byIcon(Icons.person_rounded),
        ),
        findsOneWidget,
      );
    });

    testWidgets('the balance and both month figures are masked together', (
      tester,
    ) async {
      await pump(tester, withMonth, textScale: 1);
      const balance = ValueKey('wallet-balance');
      const spent = ValueKey('month-spent');
      const liters = ValueKey('month-liters');
      // Masked when the screen opens, with only the unit showing (PU-092).
      for (final key in [balance, spent, liters]) {
        expect(textOf(tester, key), startsWith('****'), reason: '$key');
      }
      expect(textOf(tester, balance), contains(tr(en, 'allowance.currency')));
      expect(textOf(tester, liters), contains(tr(en, 'fuel.common.liters')));
      expect(find.textContaining('1,250'), findsNothing);
      expect(find.textContaining('150.50'), findsNothing);
      expect(find.textContaining('60.25'), findsNothing);

      // One eye shows all three.
      await tester.tap(find.byKey(const ValueKey('balance-toggle')));
      await tester.pump();
      expect(textOf(tester, balance), contains('1,250.50'));
      expect(textOf(tester, spent), contains('150.50'));
      expect(textOf(tester, liters), contains('60.25'));
      expect(find.textContaining('****'), findsNothing);

      // And hides them again.
      await tester.tap(find.byKey(const ValueKey('balance-toggle')));
      await tester.pump();
      for (final key in [balance, spent, liters]) {
        expect(textOf(tester, key), startsWith('****'), reason: '$key');
      }
    });

    testWidgets('the Top up pill has the plus icon', (tester) async {
      await pump(tester, withMonth, textScale: 1);
      final topUp = find.byKey(const ValueKey('top-up'));
      expect(
        find.descendant(of: topUp, matching: findSvg(FuelAssets.plus)),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: topUp,
          matching: find.text(tr(en, 'fuel.home.top_up')),
        ),
        findsOneWidget,
      );
    });

    testWidgets('the Ciro logo on the card; no bank or network mark', (
      tester,
    ) async {
      await pump(tester, withMonth, textScale: 1);
      final card = find.byKey(const ValueKey('wallet-card'));
      expect(
        find.descendant(of: card, matching: find.byType(FuelLogo)),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card, matching: find.byType(Image)),
        findsWidgets,
      );
      for (final mark in [
        FuelAssets.bankIcon,
        FuelAssets.blueBankIcon,
        FuelAssets.mada,
      ]) {
        expect(findSvg(mark), findsNothing, reason: mark);
      }
      for (final text in ['VISA', 'mada', 'Rajhi', 'rajhi', 'الراجحي']) {
        expect(find.textContaining(text), findsNothing, reason: text);
      }
    });

    testWidgets('the rest in the prototype\'s style (PU-094)', (tester) async {
      await pump(tester, withMonth, textScale: 1);
      // Padding 18 on both sides.
      final card = tester.getRect(find.byKey(const ValueKey('wallet-card')));
      expect(card.left, 18);
      expect(card.right, 360 - 18);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('start-fueling')),
          matching: findSvg(FuelAssets.fuel),
        ),
        findsOneWidget,
      );
      await reveal(tester, find.byKey(const ValueKey('add-car')));
      final title = tester.widget<Text>(find.text(tr(en, 'fuel.home.my_cars')));
      expect(title.style?.fontSize, 18);
      expect(title.style?.fontWeight, FontWeight.w700);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('add-car')),
          matching: findSvg(FuelAssets.plus),
        ),
        findsOneWidget,
      );
      await reveal(tester, find.byKey(const ValueKey('open-stations')));
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('open-stations')),
          matching: findSvg(FuelAssets.pin),
        ),
        findsOneWidget,
      );
    });

    for (final locale in kLocales) {
      testWidgets('lays out in ${locale.languageCode} at 2x, shown', (
        tester,
      ) async {
        await pump(tester, withMonth, locale: locale);
        await tester.tap(find.byKey(const ValueKey('balance-toggle')));
        await tester.pump();
        expect(textOf(tester, const ValueKey('month-spent')), contains('150'));
        expectNoRawFuelKeys(tester);
        expectNoOverflow(tester);
        expectDirection(tester, locale);
      });
    }
  });

  testWidgets('Top up, Add car and a car tile each open their page', (
    tester,
  ) async {
    await pump(
      tester,
      FuelHomeState(loading: false, carsLoaded: true, cars: [car('1')]),
    );
    await tester.tap(find.byKey(const ValueKey('top-up')));
    await go(tester);
    expect(find.text('TOP UP'), findsOneWidget);

    await pump(
      tester,
      FuelHomeState(loading: false, carsLoaded: true, cars: [car('1')]),
    );
    await reveal(tester, find.byKey(const ValueKey('add-car')));
    await tester.tap(find.byKey(const ValueKey('add-car')));
    await go(tester);
    expect(find.text('NEW CAR'), findsOneWidget);

    await pump(
      tester,
      FuelHomeState(loading: false, carsLoaded: true, cars: [car('1')]),
    );
    await reveal(tester, find.byKey(const ValueKey('car-tile-1')));
    await tester.tap(find.byKey(const ValueKey('car-tile-1')));
    await go(tester);
    expect(find.text('CAR 1'), findsOneWidget);
  });
}
