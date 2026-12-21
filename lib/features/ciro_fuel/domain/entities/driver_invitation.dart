import 'package:equatable/equatable.dart';

import 'fuel_enums.dart';
import 'person.dart';

/// The car as an invitation shows it: enough for a card, no more.
class InvitationCar extends Equatable {
  const InvitationCar({
    required this.id,
    this.brand = '',
    this.model = '',
    this.licensePlate = '',
    this.imageUrl,
    this.fuelType,
  });

  final String id;
  final String brand;
  final String model;
  final String licensePlate;
  final String? imageUrl;
  final FuelType? fuelType;

  @override
  List<Object?> get props => [
    id,
    brand,
    model,
    licensePlate,
    imageUrl,
    fuelType,
  ];
}

/// An owner's invitation to drive a car (FR-070 – FR-073).
class DriverInvitation extends Equatable {
  const DriverInvitation({
    required this.id,
    required this.direction,
    required this.ownerId,
    required this.driverId,
    required this.carId,
    required this.status,
    this.car,
    this.counterpart,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;

  /// [InvitationDirection.received]: I am the driver; sent: I am the owner.
  final InvitationDirection direction;
  final String ownerId;
  final String driverId;
  final String carId;
  final InvitationStatus status;
  final InvitationCar? car;

  /// The other party: the owner on a received invitation, the driver on a
  /// sent one.
  final Person? counterpart;
  final DateTime createdAt;
  final DateTime updatedAt;

  bool get isPending => status == InvitationStatus.sent;

  DriverInvitation copyWith({InvitationStatus? status}) => DriverInvitation(
    id: id,
    direction: direction,
    ownerId: ownerId,
    driverId: driverId,
    carId: carId,
    status: status ?? this.status,
    car: car,
    counterpart: counterpart,
    createdAt: createdAt,
    updatedAt: updatedAt,
  );

  @override
  List<Object?> get props => [
    id,
    direction,
    ownerId,
    driverId,
    carId,
    status,
    car,
    counterpart,
    createdAt,
    updatedAt,
  ];
}
