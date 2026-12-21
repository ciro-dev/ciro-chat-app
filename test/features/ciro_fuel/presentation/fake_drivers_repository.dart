import 'dart:async';

import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/driver_invitation.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/person.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/repositories/drivers_repository.dart';
import 'package:fpdart/fpdart.dart';

/// A [DriversRepository] backed by stream controllers, so a test can push
/// cache changes and choose what each write returns.
class FakeDriversRepository implements DriversRepository {
  final received = StreamController<List<DriverInvitation>>.broadcast();
  final sent = StreamController<List<DriverInvitation>>.broadcast();
  final people = StreamController<Map<String, Person>>.broadcast();

  FuelFailure? failure;
  final calls = <String>[];

  Either<FuelFailure, T> _result<T>(T value) =>
      failure == null ? right(value) : left(failure!);

  @override
  Stream<List<DriverInvitation>> watchReceived() => received.stream;

  @override
  Stream<List<DriverInvitation>> watchSent() => sent.stream;

  @override
  Stream<Map<String, Person>> watchPeople() => people.stream;

  @override
  Future<Either<FuelFailure, Unit>> refreshInvitations() async {
    calls.add('refresh');
    return _result(unit);
  }

  @override
  Future<Either<FuelFailure, DriverInvitation>> invite({
    required String carId,
    required String driverId,
  }) async {
    calls.add('invite:$carId:$driverId');
    return _result(
      DriverInvitation(
        id: 'new',
        direction: InvitationDirection.sent,
        ownerId: 'o1',
        driverId: driverId,
        carId: carId,
        status: InvitationStatus.sent,
        createdAt: DateTime.utc(2026),
        updatedAt: DateTime.utc(2026),
      ),
    );
  }

  @override
  Future<Either<FuelFailure, Unit>> accept(String invitationId) async {
    calls.add('accept:$invitationId');
    return _result(unit);
  }

  @override
  Future<Either<FuelFailure, Unit>> reject(String invitationId) async {
    calls.add('reject:$invitationId');
    return _result(unit);
  }

  @override
  Future<Either<FuelFailure, Unit>> cancel(String invitationId) async {
    calls.add('cancel:$invitationId');
    return _result(unit);
  }

  @override
  Future<Either<FuelFailure, Unit>> removeDriver({
    required String carId,
    required String driverId,
  }) async {
    calls.add('remove:$carId:$driverId');
    return _result(unit);
  }

  @override
  Future<Either<FuelFailure, List<String>>> ownerDriverIds() async =>
      _result(<String>[]);

  Future<void> close() async {
    await received.close();
    await sent.close();
    await people.close();
  }
}

DriverInvitation invitation({
  String id = 'i1',
  InvitationDirection direction = InvitationDirection.received,
  InvitationStatus status = InvitationStatus.sent,
  String carId = 'c1',
  String ownerId = 'o1',
  String driverId = 'd1',
  Person? counterpart,
  InvitationCar? car,
}) => DriverInvitation(
  id: id,
  direction: direction,
  ownerId: ownerId,
  driverId: driverId,
  carId: carId,
  status: status,
  car:
      car ??
      const InvitationCar(
        id: 'c1',
        brand: 'Toyota',
        model: 'Camry',
        licensePlate: 'ABD1234',
      ),
  counterpart: counterpart,
  createdAt: DateTime.utc(2026, 5),
  updatedAt: DateTime.utc(2026, 5),
);
