import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/station.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/stations_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/info/stations_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../fuel_ui_test_helpers.dart';

class _MockCubit extends MockCubit<StationsState> implements StationsCubit {}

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
    StationsState state, {
    Locale locale = const Locale('en'),
    double textScale = 2,
  }) async {
    stub(cubit, state);
    await pumpUi(
      tester,
      const StationsPage(),
      providers: [BlocProvider<StationsCubit>.value(value: cubit)],
      locale: locale,
      textScale: textScale,
      height: 2000,
    );
  }

  Station station(String id, String name) => Station(
    id: id,
    name: name,
    address: '$name street, Riyadh',
    lat: 24.7,
    lng: 46.7,
    fuelTypes: const {FuelType.gasoline91, FuelType.diesel},
    isActive: true,
  );

  final entries = [
    StationEntry(station('a', 'Olaya'), distanceM: 350),
    StationEntry(station('b', 'Malaz'), distanceM: 1240),
  ];

  for (final locale in kLocales) {
    testWidgets('nearest first with distances in ${locale.languageCode}', (
      tester,
    ) async {
      await pump(
        tester,
        StationsState(entries: entries, loaded: true, locationKnown: true),
        locale: locale,
      );
      expect(find.byKey(const ValueKey('station-a')), findsOneWidget);
      expect(find.byKey(const ValueKey('station-distance-a')), findsOneWidget);
      expect(find.byKey(const ValueKey('station-distance-b')), findsOneWidget);
      expect(find.byKey(const ValueKey('stations-location-off')), findsNothing);
      // Order on screen follows the list.
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('station-a'))).dy,
        lessThan(tester.getTopLeft(find.byKey(const ValueKey('station-b'))).dy),
      );
      expectNoRawFuelKeys(tester);
      expectNoOverflow(tester);
      expectDirection(tester, locale);
    });
  }

  testWidgets('distances read in meters below a kilometer and km above', (
    tester,
  ) async {
    await pump(
      tester,
      StationsState(entries: entries, loaded: true, locationKnown: true),
      textScale: 1,
    );
    expect(find.text('350 m'), findsOneWidget);
    expect(find.text('1.2 km'), findsOneWidget);
  });

  testWidgets('location denied: a note, no distances', (tester) async {
    await pump(
      tester,
      StationsState(
        entries: [
          StationEntry(station('a', 'Olaya')),
          StationEntry(station('b', 'Malaz')),
        ],
        loaded: true,
        locationResolved: true,
      ),
      textScale: 1,
    );
    expect(find.byKey(const ValueKey('stations-location-off')), findsOneWidget);
    expect(find.byKey(const ValueKey('station-distance-a')), findsNothing);
    expect(find.byKey(const ValueKey('station-a')), findsOneWidget);
  });

  testWidgets('no location note while the permission is still being asked', (
    tester,
  ) async {
    await pump(
      tester,
      StationsState(
        entries: [StationEntry(station('a', 'Olaya'))],
        loaded: true,
      ),
      textScale: 1,
    );
    expect(find.byKey(const ValueKey('stations-location-off')), findsNothing);
  });

  testWidgets('a station lists its address and fuel types', (tester) async {
    await pump(
      tester,
      StationsState(
        entries: [entries.first],
        loaded: true,
        locationKnown: true,
      ),
      textScale: 1,
    );
    expect(find.text('Olaya street, Riyadh'), findsOneWidget);
    expect(find.textContaining('Gasoline 91'), findsOneWidget);
    expect(find.textContaining('Diesel'), findsOneWidget);
  });

  testWidgets('no stations yet', (tester) async {
    await pump(tester, const StationsState(loaded: true));
    expect(find.byKey(const ValueKey('stations-empty')), findsOneWidget);
    expectNoRawFuelKeys(tester);
  });

  testWidgets('a failure with nothing cached shows Retry', (tester) async {
    await pump(
      tester,
      const StationsState(loaded: true, error: FuelErrorCode.unknown),
      textScale: 1,
    );
    expect(find.byKey(const ValueKey('stations-error')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('stations-retry')));
    verify(() => cubit.refresh()).called(1);
  });

  testWidgets('offline keeps the cached list and says when it was updated', (
    tester,
  ) async {
    await pump(
      tester,
      StationsState(
        entries: entries,
        loaded: true,
        locationKnown: true,
        error: FuelErrorCode.offline,
        syncedAt: DateTime.now().subtract(const Duration(days: 1)),
      ),
      textScale: 1,
    );
    expect(find.byKey(const ValueKey('stations-last-updated')), findsOneWidget);
    expect(find.byKey(const ValueKey('station-a')), findsOneWidget);
  });

  testWidgets('loading shows a spinner', (tester) async {
    await pump(tester, const StationsState());
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });
}
