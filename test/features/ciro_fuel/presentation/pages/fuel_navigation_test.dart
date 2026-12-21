import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/core/routing/app_router.dart' show AppRouterName;
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_session.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/fuel_home_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/fuel_session_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/fuel_start_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/fuel_home_page.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/fuel_navigation.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/session/fuel_session_page.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/start/fuel_start_page.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/bloc/parent_wallet_cubit.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import '../fuel_ui_test_helpers.dart';

class _MockHome extends MockCubit<FuelHomeState> implements FuelHomeCubit {}

class _MockWallet extends MockCubit<ParentWalletState>
    implements ParentWalletCubit {}

class _MockStart extends MockCubit<FuelStartState> implements FuelStartCubit {}

class _MockSession extends MockCubit<FuelSessionState>
    implements FuelSessionCubit {}

/// The fuel flow on a router laid out like the app's: every fuel route is top
/// level, so a `go` keeps only the page it opens.
void main() {
  setUpAll(initUiTests);

  late _MockHome home;
  late _MockWallet wallet;
  late _MockStart start;
  late _MockSession session;

  final started = StartedSession(
    session: FuelSession(
      id: 'v1',
      carId: 'c1',
      driverId: 'd1',
      stationId: 'st1',
      status: SessionStatus.tagScanned,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    ),
    car: Car(
      id: 'c1',
      ownerId: 'd1',
      relation: CarRelation.owner,
      brand: 'Toyota',
      model: 'Camry',
      licensePlate: 'ABC1234',
      vehicleCategory: VehicleCategory.sedan,
      fuelType: FuelType.gasoline95,
      tankCapacityMl: 60000,
      hasTag: true,
      updatedAt: DateTime(2026),
    ),
  );

  setUp(() {
    home = _MockHome();
    wallet = _MockWallet();
    start = _MockStart();
    session = _MockSession();
    stub(home, const FuelHomeState(loading: false));
    stub(wallet, const ParentWalletState(loaded: true));
    // Start after the car tag was read: the session is open on the server.
    stub(start, StartStarted(started));
    stub(session, const FuelSessionState(phase: SessionPhase.expired));
    when(() => home.load()).thenAnswer((_) async {});
    when(() => home.isClosed).thenReturn(false);
    when(() => start.init()).thenAnswer((_) async {});
    when(() => start.recheck()).thenAnswer((_) async {});
    when(() => start.onAppPaused()).thenAnswer((_) async {});
    when(() => start.setOwnerBalance(any())).thenReturn(null);
  });

  Future<void> pumpFlow(WidgetTester tester, String initial) async {
    tester.view.physicalSize = const Size(360, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    final router = GoRouter(
      initialLocation: initial,
      observers: [fuelRouteObserver],
      routes: [
        GoRoute(
          path: '/',
          builder: (context, _) => Scaffold(
            body: Center(
              child: TextButton(
                key: const ValueKey('open-fuel'),
                onPressed: () => context.push(AppRouterName.fuelHome),
                child: const Text('CHATS'),
              ),
            ),
          ),
        ),
        GoRoute(
          path: AppRouterName.fuelHome,
          builder: (_, _) => MultiBlocProvider(
            providers: [
              BlocProvider<FuelHomeCubit>.value(value: home),
              BlocProvider<ParentWalletCubit>.value(value: wallet),
            ],
            child: const FuelHomePage(),
          ),
        ),
        GoRoute(
          path: AppRouterName.fuelStart,
          builder: (_, _) => BlocProvider<FuelStartCubit>.value(
            value: start,
            child: const FuelStartPage(isAndroid: true),
          ),
        ),
        GoRoute(
          path: AppRouterName.fuelSession,
          builder: (_, state) => BlocProvider<FuelSessionCubit>.value(
            value: session,
            child: FuelSessionPage(
              sessionId: state.pathParameters['sessionId']!,
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.runAsync(() async {
      await tester.pumpWidget(
        EasyLocalization(
          supportedLocales: const [Locale('en'), Locale('ar')],
          path: 'assets/translations',
          fallbackLocale: const Locale('en'),
          startLocale: const Locale('en'),
          child: Builder(
            builder: (context) => MaterialApp.router(
              routerConfig: router,
              locale: context.locale,
              supportedLocales: context.supportedLocales,
              localizationsDelegates: context.localizationDelegates,
            ),
          ),
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));
    });
    await settle(tester);
  }

  Future<void> tapKey(WidgetTester tester, String key) async {
    await tester.tap(find.byKey(ValueKey(key)));
    await settle(tester);
  }

  /// Chats → fuel home → Start, as a driver gets there.
  Future<void> openStart(WidgetTester tester) async {
    await pumpFlow(tester, '/');
    await tapKey(tester, 'open-fuel');
    await tapKey(tester, 'start-fueling');
    expect(find.byType(FuelStartPage), findsOneWidget);
  }

  testWidgets('Back on a Start page with nothing under it goes to the fuel '
      'home instead of throwing', (tester) async {
    await pumpFlow(tester, AppRouterName.fuelStart);
    await tapKey(tester, 'header-back');
    expect(tester.takeException(), isNull);
    expect(find.byType(FuelHomePage), findsOneWidget);
    expect(find.byType(FuelStartPage), findsNothing);
  });

  testWidgets('Back on Start after the tag read returns to the fuel home, '
      'which reloads', (tester) async {
    await openStart(tester);
    await tapKey(tester, 'header-back');
    expect(tester.takeException(), isNull);
    expect(find.byType(FuelHomePage), findsOneWidget);
    verify(() => home.load()).called(1);
  });

  testWidgets('the session takes Start\'s place; leaving it goes to the '
      'fuel home, and Back there still reaches the chats', (tester) async {
    await openStart(tester);
    await tapKey(tester, 'continue');
    expect(find.byType(FuelSessionPage), findsOneWidget);

    await tapKey(tester, 'expired-home');
    expect(tester.takeException(), isNull);
    expect(find.byType(FuelHomePage), findsOneWidget);
    expect(find.byType(FuelStartPage), findsNothing);
    verify(() => home.load()).called(1);

    await tester.tap(
      find.descendant(
        of: find.byKey(const ValueKey('home-top-bar')),
        matching: find.byIcon(Icons.arrow_back_ios_new_rounded),
      ),
    );
    await settle(tester);
    expect(find.text('CHATS'), findsOneWidget);
  });

  testWidgets('Start again puts Start in the session\'s place; Back from it '
      'goes to the fuel home', (tester) async {
    await openStart(tester);
    await tapKey(tester, 'continue');
    await tapKey(tester, 'start-again');
    expect(find.byType(FuelStartPage), findsOneWidget);
    expect(find.byType(FuelSessionPage), findsNothing);

    await tapKey(tester, 'header-back');
    expect(tester.takeException(), isNull);
    expect(find.byType(FuelHomePage), findsOneWidget);
  });

  testWidgets('a session with nothing under it leaves to the fuel home', (
    tester,
  ) async {
    await pumpFlow(tester, AppRouterName.fuelSessionPath('v1'));
    await tapKey(tester, 'expired-home');
    expect(tester.takeException(), isNull);
    expect(find.byType(FuelHomePage), findsOneWidget);
  });
}

Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  await tester.pump(const Duration(milliseconds: 500));
}
