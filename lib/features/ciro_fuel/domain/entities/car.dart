import 'package:equatable/equatable.dart';

import 'fuel_enums.dart';
import 'person.dart';

class Car extends Equatable {
  const Car({
    required this.id,
    required this.ownerId,
    required this.relation,
    this.owner,
    required this.brand,
    required this.model,
    required this.licensePlate,
    required this.vehicleCategory,
    this.fuelType,
    this.tankCapacityMl,
    this.lifetimeKm = 0,
    this.imageUrl,
    this.isActive = true,
    this.hasTag = false,
    this.tagSuffix,
    this.driverIds = const [],
    this.ownershipCategory,
    this.ownershipRecordId,
    required this.updatedAt,
  });

  final String id;
  final String ownerId;
  final CarRelation relation;
  final Person? owner;
  final String brand;
  final String model;
  final String licensePlate;
  final VehicleCategory vehicleCategory;
  final FuelType? fuelType;
  final int? tankCapacityMl;
  final int lifetimeKm;
  final String? imageUrl;
  final bool isActive;
  final bool hasTag;

  /// The last characters of the paired tag's UID, for the main owner only
  /// (FR-069). The full UID is never kept: it starts fueling, and a driver or
  /// co-owner never gets it (API.md §5).
  final String? tagSuffix;
  final List<String> driverIds;
  final OwnershipCategory? ownershipCategory;
  final String? ownershipRecordId;
  final DateTime updatedAt;

  bool get canBeFueled =>
      isActive && hasTag && fuelType != null && (tankCapacityMl ?? 0) > 0;

  Car copyWith({
    OwnershipCategory? ownershipCategory,
    String? ownershipRecordId,
    List<String>? driverIds,
  }) => Car(
    id: id,
    ownerId: ownerId,
    relation: relation,
    owner: owner,
    brand: brand,
    model: model,
    licensePlate: licensePlate,
    vehicleCategory: vehicleCategory,
    fuelType: fuelType,
    tankCapacityMl: tankCapacityMl,
    lifetimeKm: lifetimeKm,
    imageUrl: imageUrl,
    isActive: isActive,
    hasTag: hasTag,
    tagSuffix: tagSuffix,
    driverIds: driverIds ?? this.driverIds,
    ownershipCategory: ownershipCategory ?? this.ownershipCategory,
    ownershipRecordId: ownershipRecordId ?? this.ownershipRecordId,
    updatedAt: updatedAt,
  );

  @override
  List<Object?> get props => [
    id,
    ownerId,
    relation,
    owner,
    brand,
    model,
    licensePlate,
    vehicleCategory,
    fuelType,
    tankCapacityMl,
    lifetimeKm,
    imageUrl,
    isActive,
    hasTag,
    tagSuffix,
    driverIds,
    ownershipCategory,
    ownershipRecordId,
    updatedAt,
  ];
}
