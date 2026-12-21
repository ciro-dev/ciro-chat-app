import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_prices.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/fuel_prices_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/info/fuel_prices_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../fuel_ui_test_helpers.dart';

class _MockCubit extends MockCubit<FuelPricesState>
    implements FuelPricesCubit {}

void main() {
  setUpAll(() {
    initUiTests();
    dotenv.loadFromString(envString: 'API_URL=http://localhost');
  });

  late _MockCubit cubit;
  setUp(() {
    cubit = _MockCubit();
    when(() => cubit.close()).thenAnswer((_) async {});
    when(() => cubit.refresh()).thenAnswer((_) async {});
  });

  Future<void> pump(
    WidgetTester tester,
    FuelPricesState state, {
    Locale locale = const Locale('en'),
    double textScale = 2,
  }) async {
    stub(cubit, state);
    await pumpUi(
      tester,
      const FuelPricesPage(),
      providers: [BlocProvider<FuelPricesCubit>.value(value: cubit)],
      locale: locale,
      textScale: textScale,
      height: 2000,
    );
  }

  final prices = FuelPrices(
    priceMilli: const {
      FuelType.gasoline91: 2180,
      FuelType.gasoline95: 2330,
      FuelType.gasoline98: 2700,
      FuelType.diesel: 1660,
      FuelType.kerosene: 1040,
    },
    updatedAt: DateTime.utc(2026, 5, 1, 6),
  );

  for (final locale in kLocales) {
    testWidgets('five types with two decimals in ${locale.languageCode}', (
      tester,
    ) async {
      await pump(
        tester,
        FuelPricesState(prices: prices, loaded: true),
        locale: locale,
      );
      for (final t in FuelType.values) {
        expect(
          find.byKey(ValueKey('price-${t.name}')),
          findsOneWidget,
          reason: t.name,
        );
      }
      expect(find.byKey(const ValueKey('prices-updated')), findsOneWidget);
      expectNoRawFuelKeys(tester);
      expectNoOverflow(tester);
      expectDirection(tester, locale);
    });
  }

  testWidgets('shows each price with 2 decimals', (tester) async {
    await pump(
      tester,
      FuelPricesState(prices: prices, loaded: true),
      textScale: 1,
    );
    expect(find.textContaining('2.18'), findsOneWidget);
    expect(find.textContaining('2.33'), findsOneWidget);
    expect(find.textContaining('2.70'), findsOneWidget);
    expect(find.textContaining('1.66'), findsOneWidget);
    expect(find.textContaining('1.04'), findsOneWidget);
  });

  testWidgets('a price that is not a whole halala keeps its 3 decimals', (
    tester,
  ) async {
    await pump(
      tester,
      FuelPricesState(
        prices: FuelPrices(
          priceMilli: const {FuelType.diesel: 1665},
          updatedAt: DateTime.utc(2026, 5, 1),
        ),
        loaded: true,
      ),
      textScale: 1,
    );
    expect(find.textContaining('1.665'), findsOneWidget);
    // A type the server did not price shows a dash.
    expect(find.text('—'), findsNWidgets(4));
  });

  testWidgets('"last updated" is the server\'s updatedAt', (tester) async {
    await pump(
      tester,
      FuelPricesState(prices: prices, loaded: true),
      textScale: 1,
    );
    expect(find.textContaining('May 1, 2026'), findsOneWidget);
  });

  testWidgets('prices not set: the plain message with Retry', (tester) async {
    await pump(
      tester,
      const FuelPricesState(
        loaded: true,
        error: FuelErrorCode.pricesUnavailable,
      ),
      textScale: 1,
    );
    expect(find.byKey(const ValueKey('prices-error')), findsOneWidget);
    expect(
      find.text('Fuel prices are not available right now. Try again later.'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('prices-retry')));
    verify(() => cubit.refresh()).called(1);
  });

  testWidgets(
    'offline with cached prices keeps them and says when they were synced',
    (tester) async {
      await pump(
        tester,
        FuelPricesState(
          prices: prices,
          loaded: true,
          error: FuelErrorCode.offline,
          syncedAt: DateTime.now().subtract(const Duration(hours: 3)),
        ),
        textScale: 1,
      );
      expect(find.byKey(const ValueKey('price-diesel')), findsOneWidget);
      expect(find.byKey(const ValueKey('prices-last-synced')), findsOneWidget);
      expect(find.byKey(const ValueKey('prices-error')), findsNothing);
    },
  );

  testWidgets('loading shows a spinner', (tester) async {
    await pump(tester, const FuelPricesState());
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });
}
