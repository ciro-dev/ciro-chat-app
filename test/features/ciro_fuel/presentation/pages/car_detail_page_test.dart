import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/person.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/car_detail_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/cars/car_detail_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../fake_transactions_repository.dart';
import '../fuel_ui_test_helpers.dart';

class _MockDetail extends MockCubit<CarDetailState> implements CarDetailCubit {}

void main() {
  setUpAll(() {
    initUiTests();
    dotenv.loadFromString(envString: 'API_URL=http://localhost');
    registerFallbackValue(OwnershipCategory.private);
  });

  late _MockDetail cubit;
  setUp(() {
    cubit = _MockDetail();
    when(() => cubit.close()).thenAnswer((_) async {});
    when(() => cubit.delete()).thenAnswer((_) async {});
    when(() => cubit.changeCategory(any())).thenAnswer((_) async {});
    when(() => cubit.refresh()).thenAnswer((_) async {});
    when(() => cubit.unpairTag()).thenAnswer((_) async {});
  });

  Car car({
    bool tag = true,
    CarRelation relation = CarRelation.owner,
    FuelType? fuel = FuelType.gasoline95,
    int? tank = 60000,
    String? suffix,
  }) => Car(
    id: 'c1',
    ownerId: 'o1',
    relation: relation,
    owner: relation == CarRelation.driver
        ? const Person(id: 'o1', name: 'Sara')
        : null,
    brand: 'Toyota',
    model: 'Camry',
    licensePlate: 'ABD1234',
    vehicleCategory: VehicleCategory.sedan,
    fuelType: fuel,
    tankCapacityMl: tank,
    lifetimeKm: 152000,
    hasTag: tag,
    tagSuffix: suffix,
    ownershipCategory: OwnershipCategory.private,
    updatedAt: DateTime.utc(2026, 5, 1),
  );

  Future<void> pump(
    WidgetTester tester,
    CarDetailState state, {
    Locale locale = const Locale('en'),
  }) async {
    stub(cubit, state);
    await pumpUi(
      tester,
      const CarDetailPage(),
      providers: [BlocProvider<CarDetailCubit>.value(value: cubit)],
      extraRoutes: {
        '/wallet/fuel/cars/c1/edit': (_) =>
            const Scaffold(body: Text('EDIT PAGE')),
        '/wallet/fuel/transactions': (_) =>
            const Scaffold(body: Text('HISTORY PAGE')),
        '/wallet/fuel/transactions/:id': (_) =>
            const Scaffold(body: Text('ONE TX')),
      },
      locale: locale,
      textScale: 2,
      // The owner's tag actions (FR-069) made the page taller.
      height: 2600,
    );
  }

  CarDetailState owner({Car? c}) =>
      CarDetailState(car: c ?? car(), loaded: true);

  for (final locale in kLocales) {
    testWidgets('owner view in ${locale.languageCode}', (tester) async {
      await pump(tester, owner(), locale: locale);
      expect(find.byKey(const ValueKey('car-edit')), findsOneWidget);
      expect(find.byKey(const ValueKey('car-delete')), findsOneWidget);
      expect(find.byKey(const ValueKey('change-category')), findsOneWidget);
      expect(find.byKey(const ValueKey('read-only')), findsNothing);
      expectNoRawFuelKeys(tester);
      expectNoOverflow(tester);
      expectDirection(tester, locale);
    });
  }

  testWidgets('shows every field', (tester) async {
    await pump(tester, owner());
    expect(find.text('ABD1234'), findsOneWidget);
    expect(find.text('Sedan'), findsOneWidget);
    expect(find.text('Gasoline 95'), findsOneWidget);
    expect(find.textContaining('60'), findsWidgets);
    expect(find.textContaining('152000'), findsOneWidget);
    expect(find.text('Private'), findsOneWidget);
  });

  testWidgets('no tag: says the car can not be fueled yet', (tester) async {
    await pump(tester, owner(c: car(tag: false)));
    expect(find.byKey(const ValueKey('tag-missing')), findsOneWidget);
    expect(
      find.text(tr(const Locale('en'), 'fuel.cars.detail.no_tag')),
      findsOneWidget,
    );
  });

  testWidgets('a tag but no fuel type: asks to complete the car', (
    tester,
  ) async {
    await pump(tester, owner(c: car(fuel: null)));
    expect(
      find.text(tr(const Locale('en'), 'fuel.cars.detail.incomplete')),
      findsOneWidget,
    );
  });

  testWidgets('tag paired and complete', (tester) async {
    await pump(tester, owner());
    expect(find.byKey(const ValueKey('tag-paired')), findsOneWidget);
  });

  testWidgets('a driver sees it read-only, with no Edit or Delete', (
    tester,
  ) async {
    await pump(tester, owner(c: car(relation: CarRelation.driver)));
    expect(find.byKey(const ValueKey('read-only')), findsOneWidget);
    expect(find.byKey(const ValueKey('car-edit')), findsNothing);
    expect(find.byKey(const ValueKey('car-delete')), findsNothing);
    expect(find.byKey(const ValueKey('change-category')), findsNothing);
    expect(find.text('Sara'), findsOneWidget);
  });

  testWidgets('Delete asks first and says drivers lose access, history stays', (
    tester,
  ) async {
    await pump(tester, owner());
    await tester.tap(find.byKey(const ValueKey('car-delete')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(
      find.text(tr(const Locale('en'), 'fuel.cars.detail.delete_body')),
      findsOneWidget,
    );
    expect(find.textContaining('lose access'), findsOneWidget);
    expect(find.textContaining('stay in your history'), findsOneWidget);
    verifyNever(() => cubit.delete());

    await tester.tap(find.byKey(const ValueKey('delete-cancel')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    verifyNever(() => cubit.delete());

    await tester.tap(find.byKey(const ValueKey('car-delete')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byKey(const ValueKey('delete-confirm')));
    await tester.pump();
    verify(() => cubit.delete()).called(1);
  });

  testWidgets('Change opens the categories and sends the pick', (tester) async {
    await pump(tester, owner());
    await tester.tap(find.byKey(const ValueKey('change-category')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byKey(const ValueKey('category-business')));
    await tester.pump();
    verify(() => cubit.changeCategory(OwnershipCategory.business)).called(1);
  });

  testWidgets('Edit opens the form', (tester) async {
    await pump(tester, owner());
    await tester.tap(find.byKey(const ValueKey('car-edit')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('EDIT PAGE'), findsOneWidget);
  });

  testWidgets('an error is shown with its own text', (tester) async {
    await pump(
      tester,
      CarDetailState(car: car(), loaded: true, error: FuelErrorCode.carBusy),
    );
    expect(
      find.text(tr(const Locale('en'), 'fuel.errors.carBusy')),
      findsOneWidget,
    );
  });

  testWidgets('nothing cached and failed: the error with Retry', (
    tester,
  ) async {
    await pump(
      tester,
      const CarDetailState(loaded: true, error: FuelErrorCode.notFound),
    );
    expect(find.byKey(const ValueKey('detail-retry')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('detail-retry')));
    verify(() => cubit.refresh()).called(1);
  });

  testWidgets('a pending delete or change disables the buttons', (
    tester,
  ) async {
    await pump(tester, CarDetailState(car: car(), loaded: true, busy: true));
    expect(
      tester
          .widget<FilledButton>(find.byKey(const ValueKey('car-edit')))
          .onPressed,
      isNull,
    );
  });

  group('recent fuelings (FR-067)', () {
    testWidgets('the owner sees the newest ones and Full history', (
      tester,
    ) async {
      await pump(
        tester,
        CarDetailState(
          car: car(),
          loaded: true,
          recent: [
            for (final n in [1, 2, 3]) item(t: tx(id: 't$n')),
          ],
        ),
      );
      expect(find.byKey(const ValueKey('recent-section')), findsOneWidget);
      expect(find.byKey(const ValueKey('tx-tile-t1')), findsOneWidget);
      expect(find.byKey(const ValueKey('tx-tile-t3')), findsOneWidget);
      expect(find.byKey(const ValueKey('full-history')), findsOneWidget);
      expectNoRawFuelKeys(tester);
      expectNoOverflow(tester);
    });

    testWidgets('Full history opens the history for this car', (tester) async {
      await pump(tester, CarDetailState(car: car(), loaded: true));
      expect(find.byKey(const ValueKey('recent-empty')), findsOneWidget);
      await tester.ensureVisible(find.byKey(const ValueKey('full-history')));
      await tester.tap(find.byKey(const ValueKey('full-history')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('HISTORY PAGE'), findsOneWidget);
    });

    testWidgets('a driver sees no history of the owner', (tester) async {
      await pump(
        tester,
        CarDetailState(car: car(relation: CarRelation.driver), loaded: true),
      );
      expect(find.byKey(const ValueKey('recent-section')), findsNothing);
      expect(find.byKey(const ValueKey('full-history')), findsNothing);
    });
  });

  group('tag (FR-069)', () {
    testWidgets('the owner sees the last 4 characters, Replace and Unpair', (
      tester,
    ) async {
      await pump(tester, owner(c: car(suffix: 'E6F7')));
      expect(
        find.text(
          tr(
            const Locale('en'),
            'fuel.cars.tag.paired',
          ).replaceAll('{suffix}', 'E6F7'),
        ),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('tag-replace')), findsOneWidget);
      expect(find.byKey(const ValueKey('tag-unpair')), findsOneWidget);
      expect(find.byKey(const ValueKey('tag-pair')), findsNothing);
    });

    testWidgets('a driver never sees any part of the tag, nor its actions', (
      tester,
    ) async {
      // Even if a suffix reached the entity, the page does not show it.
      await pump(
        tester,
        owner(
          c: car(relation: CarRelation.driver, suffix: 'E6F7'),
        ),
      );
      expect(find.textContaining('E6F7'), findsNothing);
      expect(find.byKey(const ValueKey('tag-replace')), findsNothing);
      expect(find.byKey(const ValueKey('tag-unpair')), findsNothing);
      expect(find.byKey(const ValueKey('tag-pair')), findsNothing);
    });

    testWidgets('no tag: Pair tag opens the form, where the tag is scanned', (
      tester,
    ) async {
      await pump(tester, owner(c: car(tag: false)));
      expect(
        find.text(tr(const Locale('en'), 'fuel.cars.detail.no_tag')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('tag-pair')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('EDIT PAGE'), findsOneWidget);
    });

    testWidgets('Unpair asks first, then unpairs', (tester) async {
      await pump(tester, owner(c: car(suffix: 'E6F7')));
      await tester.tap(find.byKey(const ValueKey('tag-unpair')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(
        find.text(tr(const Locale('en'), 'fuel.cars.tag.unpair_body')),
        findsOneWidget,
      );
      await tester.tap(find.byKey(const ValueKey('unpair-cancel')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      verifyNever(() => cubit.unpairTag());

      await tester.tap(find.byKey(const ValueKey('tag-unpair')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.tap(find.byKey(const ValueKey('unpair-confirm')));
      await tester.pump();
      verify(() => cubit.unpairTag()).called(1);
    });

    testWidgets('a pending change disables Unpair', (tester) async {
      await pump(
        tester,
        CarDetailState(car: car(suffix: 'E6F7'), loaded: true, busy: true),
      );
      final unpair = tester.widget<TextButton>(
        find.byKey(const ValueKey('tag-unpair')),
      );
      expect(unpair.onPressed, isNull);
    });
  });
}
