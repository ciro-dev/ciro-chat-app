import 'dart:async';

import 'package:ciro_chat_app/features/chat/domain/entities/chat_session.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/repositories/cars_repository.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/invite_driver_cubit.dart';
import 'package:ciro_chat_app/features/contacts/data/contacts_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../fake_drivers_repository.dart';

class _Contacts extends Mock implements ContactsService {}

class _Cars extends Mock implements CarsRepository {}

void main() {
  late _Contacts contacts;
  late _Cars cars;
  late FakeDriversRepository drivers;
  late StreamController<Car?> carStream;
  late InviteDriverCubit cubit;

  ChatSession contact(String id, String name, {String phone = ''}) =>
      ChatSession(
        id: id,
        name: name,
        lastMessage: '',
        timestamp: DateTime.utc(2026),
        avatarUrl: '',
        phoneNumber: phone,
      );

  Car car({List<String> drivers = const []}) => Car(
    id: 'c1',
    ownerId: 'o1',
    relation: CarRelation.owner,
    brand: 'Toyota',
    model: 'Camry',
    licensePlate: 'ABD1234',
    vehicleCategory: VehicleCategory.sedan,
    driverIds: drivers,
    updatedAt: DateTime.utc(2026),
  );

  setUp(() {
    contacts = _Contacts();
    cars = _Cars();
    drivers = FakeDriversRepository();
    carStream = StreamController<Car?>.broadcast();
    when(() => cars.watchCar('c1')).thenAnswer((_) => carStream.stream);
    when(() => contacts.syncContacts()).thenAnswer(
      (_) async => [
        contact('o1', 'Me (owner)'),
        contact('d1', 'Sara', phone: '+201'),
        contact('d2', 'Omar', phone: '+202'),
        contact('d3', 'Laila', phone: '+203'),
      ],
    );
    cubit = InviteDriverCubit(contacts, drivers, cars);
  });
  tearDown(() async {
    await cubit.close();
    await carStream.close();
    await drivers.close();
  });

  Future<void> pump() => Future<void>.delayed(Duration.zero);

  test('contacts come from ContactsService.syncContacts()', () async {
    await cubit.open('c1');
    expect(cubit.state.loading, isFalse);
    expect(cubit.state.contacts.map((c) => c.name), contains('Sara'));
    verify(() => contacts.syncContacts()).called(1);
  });

  test(
    'the owner, current drivers and people already invited are hidden',
    () async {
      await cubit.open('c1');
      carStream.add(car(drivers: ['d1']));
      drivers.sent.add([
        invitation(
          id: 's1',
          direction: InvitationDirection.sent,
          driverId: 'd2',
        ),
        // Rejected: can be invited again.
        invitation(
          id: 's2',
          direction: InvitationDirection.sent,
          driverId: 'd3',
          status: InvitationStatus.rejected,
        ),
        // Pending for another car: no effect here.
        invitation(
          id: 's3',
          direction: InvitationDirection.sent,
          driverId: 'd3',
          carId: 'other',
        ),
      ]);
      await pump();
      expect(cubit.state.visible.map((c) => c.userId), ['d3']);
    },
  );

  test('search filters by name and phone', () async {
    await cubit.open('c1');
    carStream.add(car());
    await pump();
    cubit.search('om');
    expect(cubit.state.visible.map((c) => c.name), ['Omar']);
    cubit.search('+203');
    expect(cubit.state.visible.map((c) => c.name), ['Laila']);
    cubit.search('');
    expect(cubit.state.visible.length, 3);
  });

  test('a refused permission is reported apart from a failed sync', () async {
    when(
      () => contacts.syncContacts(),
    ).thenThrow(Exception('Contact permission denied'));
    await cubit.open('c1');
    expect(cubit.state.contactsDenied, isTrue);
    expect(cubit.state.contactsFailed, isFalse);

    when(
      () => contacts.syncContacts(),
    ).thenThrow(Exception('Failed to synchronize'));
    await cubit.loadContacts();
    expect(cubit.state.contactsDenied, isFalse);
    expect(cubit.state.contactsFailed, isTrue);
  });

  test('send goes to the server with the car and the driver', () async {
    await cubit.open('c1');
    carStream.add(car());
    await pump();
    final sara = cubit.state.visible.firstWhere((c) => c.name == 'Sara');
    await cubit.invite(sara);
    expect(drivers.calls, contains('invite:c1:d1'));
    expect(cubit.state.sentCount, 1);
    expect(cubit.state.lastInvitedName, 'Sara');
    expect(cubit.state.sendingId, isNull);
  });

  test(
    'send is online-only: offline shows the error and sends nothing',
    () async {
      await cubit.open('c1');
      drivers.failure = const FuelFailure(FuelErrorCode.offline);
      await cubit.invite(cubit.state.contacts.first);
      expect(cubit.state.error, FuelErrorCode.offline);
      expect(cubit.state.sentCount, 0);
    },
  );

  test('inviteExists is shown as such', () async {
    await cubit.open('c1');
    drivers.failure = const FuelFailure(FuelErrorCode.inviteExists);
    await cubit.invite(cubit.state.contacts.first);
    expect(cubit.state.error, FuelErrorCode.inviteExists);
  });
}
