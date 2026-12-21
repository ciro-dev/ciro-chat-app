import 'dart:convert';

import '../../domain/entities/driver_invitation.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/person.dart';
import 'fuel_enum_codec.dart';
import 'fuel_json.dart';

/// `DriverInvitationResponseDto` and `PopulatedDriverInvitationResponseDto`
/// ↔ [DriverInvitation] ↔ `fuel_invitations` row.
class DriverInvitationModel {
  DriverInvitationModel._();

  static final _epoch = DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

  /// [direction] says whose list the JSON came from. `/received` has the
  /// owner populated, `/sent` the driver; the `POST` result has neither.
  static DriverInvitation fromJson(
    Map<String, dynamic> json, {
    required InvitationDirection direction,
  }) {
    final carMap = readMap(json['car']);
    final ownerMap = readMap(json['owner']);
    final driverMap = readMap(json['driver']);
    final counterMap = direction == InvitationDirection.received
        ? ownerMap
        : driverMap;
    return DriverInvitation(
      id: readString(json['id']),
      direction: direction,
      ownerId: readString(json['ownerId'], readString(ownerMap?['id'])),
      driverId: readString(json['driverId'], readString(driverMap?['id'])),
      carId: readString(json['carId'], readString(carMap?['id'])),
      status: FuelEnumCodec.invitation(json['status']) ?? InvitationStatus.sent,
      car: carMap == null ? null : _car(carMap),
      counterpart: counterMap == null ? null : _person(counterMap),
      createdAt: readDate(json['createdAt']) ?? _epoch,
      updatedAt: readDate(json['updatedAt']) ?? _epoch,
    );
  }

  static InvitationCar _car(Map<String, dynamic> m) => InvitationCar(
    id: readString(m['id']),
    brand: readString(m['brand']),
    model: readString(m['model']),
    licensePlate: readString(m['licensePlate']),
    imageUrl: readStringOrNull(m['image']),
    fuelType: FuelEnumCodec.fuelType(m['fuelType']),
  );

  static Person _person(Map<String, dynamic> m) => Person(
    id: readString(m['id']),
    name: readStringOrNull(m['name']),
    avatarUrl: readStringOrNull(m['avatarUrl']),
  );

  static Map<String, Object?> toRow(DriverInvitation i, {DateTime? syncedAt}) =>
      {
        'id': i.id,
        'direction': i.direction.name,
        'owner_id': i.ownerId,
        'driver_id': i.driverId,
        'car_id': i.carId,
        'status': FuelEnumCodec.invitationToWire(i.status),
        'car_json': i.car == null
            ? null
            : jsonEncode({
                'id': i.car!.id,
                'brand': i.car!.brand,
                'model': i.car!.model,
                'licensePlate': i.car!.licensePlate,
                'image': i.car!.imageUrl,
                'fuelType': i.car!.fuelType == null
                    ? null
                    : FuelEnumCodec.fuelTypeToWire(i.car!.fuelType!),
              }),
        'counterpart_name': i.counterpart?.name,
        'counterpart_avatar_url': i.counterpart?.avatarUrl,
        'created_at': i.createdAt.toUtc().toIso8601String(),
        'updated_at': i.updatedAt.toUtc().toIso8601String(),
        'synced_at': (syncedAt ?? DateTime.now()).millisecondsSinceEpoch,
      };

  static DriverInvitation fromRow(Map<String, Object?> row) {
    final direction = row['direction'] == 'sent'
        ? InvitationDirection.sent
        : InvitationDirection.received;
    final ownerId = row['owner_id']! as String;
    final driverId = row['driver_id']! as String;
    final carJson = row['car_json'] as String?;
    final name = row['counterpart_name'] as String?;
    final avatar = row['counterpart_avatar_url'] as String?;
    return DriverInvitation(
      id: row['id']! as String,
      direction: direction,
      ownerId: ownerId,
      driverId: driverId,
      carId: row['car_id']! as String,
      status: FuelEnumCodec.invitation(row['status']) ?? InvitationStatus.sent,
      car: carJson == null
          ? null
          : _car(jsonDecode(carJson) as Map<String, dynamic>),
      counterpart: name == null && avatar == null
          ? null
          : Person(
              id: direction == InvitationDirection.received
                  ? ownerId
                  : driverId,
              name: name,
              avatarUrl: avatar,
            ),
      createdAt: DateTime.parse(row['created_at']! as String),
      updatedAt: DateTime.parse(row['updated_at']! as String),
    );
  }
}
