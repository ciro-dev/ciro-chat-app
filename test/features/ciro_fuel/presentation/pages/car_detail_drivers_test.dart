import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/person.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/car_detail_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/cars/car_detail_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../fake_drivers_repository.dart';
import '../fuel_ui_test_helpers.dart';

class _MockDetail extends MockCubit<CarDetailState> implements CarDetailCubit {}

void main() {
  setUpAll(() {
    initUiTests();
    dotenv.loadFromString(envString: 'API_URL=http://localhost');
  });

  late _MockDetail cubit;
  setUp(() {
    cubit = _MockDetail();
    when(() => cubit.close()).thenAnswer((_) async {});
    when(() => cubit.refresh()).thenAnswer((_) async {});
    when(() => cubit.removeDriver(any())).thenAnswer((_) async {});
    when(() => cubit.cancelInvitation(any())).thenAnswer((_) async {});
  });

  Car car({CarRelation relation = CarRelation.owner}) => Car(
    id: 'c1',
    ownerId: 'o1',
    relation: relation,
    brand: 'Toyota',
    model: 'Camry',
    licensePlate: 'ABD1234',
    vehicleCategory: VehicleCategory.sedan,
    fuelType: FuelType.gasoline95,
    tankCapacityMl: 60000,
    hasTag: true,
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
        '/wallet/fuel/cars/c1/invite': (_) =>
            const Scaffold(body: Text('INVITE PAGE')),
      },
      locale: locale,
      textScale: 2,
      height: 3000,
    );
  }

  final sara = DriverEntry(
    person: const Person(id: 'd1', name: 'Sara'),
    categories: const [OwnershipCategory.private, OwnershipCategory.business],
  );

  CarDetailState owner({
    List<DriverEntry> drivers = const [],
    List<dynamic> invites = const [],
    String? removingId,
  }) => CarDetailState(
    car: car(),
    loaded: true,
    drivers: drivers,
    invitations: [for (final i in invites) i],
    removingId: removingId,
  );

  for (final locale in kLocales) {
    testWidgets('drivers section in ${locale.languageCode}', (tester) async {
      await pump(
        tester,
        owner(
          drivers: [sara],
          invites: [
            invitation(
              id: 's1',
              direction: InvitationDirection.sent,
              driverId: 'd2',
              counterpart: const Person(id: 'd2', name: 'Omar'),
            ),
            invitation(
              id: 's2',
              direction: InvitationDirection.sent,
              driverId: 'd3',
              status: InvitationStatus.rejected,
              counterpart: const Person(id: 'd3', name: 'Laila'),
            ),
          ],
        ),
        locale: locale,
      );
      expect(find.byKey(const ValueKey('drivers-section')), findsOneWidget);
      expect(find.byKey(const ValueKey('driver-d1')), findsOneWidget);
      expect(find.byKey(const ValueKey('driver-s1')), findsOneWidget);
      expectNoRawFuelKeys(tester);
      expectNoOverflow(tester);
      expectDirection(tester, locale);
    });
  }

  testWidgets(
    'statuses: a driver shows categories, invitations show their state',
    (tester) async {
      await pump(
        tester,
        owner(
          drivers: [sara],
          invites: [
            invitation(
              id: 's1',
              direction: InvitationDirection.sent,
              counterpart: const Person(id: 'd2', name: 'Omar'),
            ),
            invitation(
              id: 's2',
              direction: InvitationDirection.sent,
              status: InvitationStatus.rejected,
              counterpart: const Person(id: 'd3', name: 'Laila'),
            ),
          ],
        ),
      );
      expect(find.textContaining('Private, Business'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('driver-s1')),
          matching: find.text(tr(const Locale('en'), 'fuel.drivers.pending')),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('driver-s2')),
          matching: find.text(tr(const Locale('en'), 'fuel.drivers.rejected')),
        ),
        findsOneWidget,
      );
      // A declined invitation has nothing to cancel.
      expect(find.byKey(const ValueKey('driver-action-s2')), findsNothing);
    },
  );

  testWidgets('no drivers yet', (tester) async {
    await pump(tester, owner());
    expect(find.byKey(const ValueKey('drivers-empty')), findsOneWidget);
  });

  testWidgets('Invite driver opens the invite page', (tester) async {
    await pump(tester, owner());
    await tester.ensureVisible(find.byKey(const ValueKey('invite-driver')));
    await tester.tap(find.byKey(const ValueKey('invite-driver')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.text('INVITE PAGE'), findsOneWidget);
  });

  testWidgets('Remove asks first, then removes after Confirm', (tester) async {
    await pump(tester, owner(drivers: [sara]));
    await tester.ensureVisible(find.byKey(const ValueKey('driver-action-d1')));
    await tester.tap(find.byKey(const ValueKey('driver-action-d1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(find.textContaining('Sara'), findsWidgets);
    expect(
      find.text(tr(const Locale('en'), 'fuel.drivers.remove_title')),
      findsOneWidget,
    );
    verifyNever(() => cubit.removeDriver(any()));

    await tester.tap(find.byKey(const ValueKey('remove-cancel')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    verifyNever(() => cubit.removeDriver(any()));

    await tester.tap(find.byKey(const ValueKey('driver-action-d1')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.tap(find.byKey(const ValueKey('remove-confirm')));
    await tester.pump();
    verify(() => cubit.removeDriver('d1')).called(1);
  });

  testWidgets('cancel withdraws a pending invitation', (tester) async {
    await pump(
      tester,
      owner(
        invites: [
          invitation(
            id: 's1',
            direction: InvitationDirection.sent,
            counterpart: const Person(id: 'd2', name: 'Omar'),
          ),
        ],
      ),
    );
    await tester.ensureVisible(find.byKey(const ValueKey('driver-action-s1')));
    await tester.tap(find.byKey(const ValueKey('driver-action-s1')));
    verify(() => cubit.cancelInvitation('s1')).called(1);
  });

  testWidgets('a driver sees no drivers section', (tester) async {
    stub(
      cubit,
      CarDetailState(car: car(relation: CarRelation.driver), loaded: true),
    );
    await pumpUi(
      tester,
      const CarDetailPage(),
      providers: [BlocProvider<CarDetailCubit>.value(value: cubit)],
      textScale: 2,
      height: 2200,
    );
    expect(find.byKey(const ValueKey('drivers-section')), findsNothing);
    expect(find.byKey(const ValueKey('invite-driver')), findsNothing);
  });
}
