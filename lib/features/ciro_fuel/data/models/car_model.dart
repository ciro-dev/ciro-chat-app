import 'dart:convert';

import '../../domain/entities/car.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/person.dart';
import '../../domain/rules/tag_suffix.dart';
import 'fuel_enum_codec.dart';
import 'fuel_json.dart';
import 'fuel_units.dart';

/// `CarResponse` and the restricted car (API.md §5) ↔ [Car] ↔ `fuel_cars`
/// row.
class CarModel {
  CarModel._();

  static Car fromJson(
    Map<String, dynamic> json, {
    CarRelation relation = CarRelation.owner,
  }) {
    final ownerMap = readMap(json['owner']);
    final ownerId = readString(json['ownerId'], readString(ownerMap?['id']));
    final nfcId = readStringOrNull(json['nfcId']);
    final tank = readNum(json['tankCapacity']);
    final category = readMap(json['ownershipCategory']) == null
        ? FuelEnumCodec.ownership(json['ownershipCategory'])
        : null;
    final driverIds = json['driverIds'] != null
        ? readStringList(json['driverIds'])
        : readMapList(json['drivers']).map((d) => readString(d['id'])).toList();

    return Car(
      id: readString(json['id']),
      ownerId: ownerId,
      relation: relation,
      owner: ownerMap == null
          ? null
          : Person(
              id: readString(ownerMap['id']),
              name: readStringOrNull(ownerMap['name']),
              avatarUrl: readStringOrNull(ownerMap['avatarUrl']),
            ),
      brand: readString(json['brand']),
      model: readString(json['model']),
      licensePlate: readString(json['licensePlate']),
      vehicleCategory:
          FuelEnumCodec.vehicleCategory(json['vehicleCategory']) ??
          VehicleCategory.sedan,
      fuelType: FuelEnumCodec.fuelType(json['fuelType']),
      tankCapacityMl: tank == null ? null : FuelUnits.mlFromLiters(tank),
      lifetimeKm: readInt(json['lifeTimeKilometers']),
      imageUrl: readStringOrNull(json['image']),
      isActive: readBool(json['isActive'], true),
      // A co-owner or driver gets the restricted car, never with `nfcId`
      // (API.md §5): whether it has a tag is the owner's concern, so a car I
      // drive does not say "No tag".
      hasTag: nfcId != null || relation == CarRelation.driver,
      // Only the main owner keeps the last characters of the tag (FR-069);
      // a driver's car never carries any part of it.
      tagSuffix: relation == CarRelation.owner ? tagSuffix(nfcId) : null,
      driverIds: driverIds,
      ownershipCategory: category,
      updatedAt:
          readDate(json['updatedAt']) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }

  static Map<String, Object?> toRow(Car car, {DateTime? syncedAt}) => {
    'id': car.id,
    'relation': car.relation.name,
    'owner_id': car.ownerId,
    'owner_name': car.owner?.name,
    'owner_avatar_url': car.owner?.avatarUrl,
    'brand': car.brand,
    'model': car.model,
    'license_plate': car.licensePlate,
    'vehicle_category': FuelEnumCodec.vehicleCategoryToWire(
      car.vehicleCategory,
    ),
    'fuel_type': car.fuelType == null
        ? null
        : FuelEnumCodec.fuelTypeToWire(car.fuelType!),
    'tank_capacity_ml': car.tankCapacityMl,
    'lifetime_km': car.lifetimeKm,
    'image_url': car.imageUrl,
    'is_active': car.isActive ? 1 : 0,
    'has_tag': car.hasTag ? 1 : 0,
    'tag_suffix': car.relation == CarRelation.owner ? car.tagSuffix : null,
    'driver_ids': jsonEncode(car.driverIds),
    'ownership_category': car.ownershipCategory == null
        ? null
        : FuelEnumCodec.ownershipToWire(car.ownershipCategory!),
    'ownership_id': car.ownershipRecordId,
    'updated_at': car.updatedAt.toUtc().toIso8601String(),
    'synced_at': (syncedAt ?? DateTime.now()).millisecondsSinceEpoch,
  };

  static Car fromRow(Map<String, Object?> row) {
    final ownerName = row['owner_name'] as String?;
    final ownerAvatar = row['owner_avatar_url'] as String?;
    final ownerId = row['owner_id'] as String;
    return Car(
      id: row['id']! as String,
      ownerId: ownerId,
      relation: row['relation'] == 'driver'
          ? CarRelation.driver
          : CarRelation.owner,
      owner: ownerName == null && ownerAvatar == null
          ? null
          : Person(id: ownerId, name: ownerName, avatarUrl: ownerAvatar),
      brand: row['brand']! as String,
      model: row['model']! as String,
      licensePlate: row['license_plate']! as String,
      vehicleCategory:
          FuelEnumCodec.vehicleCategory(row['vehicle_category']) ??
          VehicleCategory.sedan,
      fuelType: FuelEnumCodec.fuelType(row['fuel_type']),
      tankCapacityMl: row['tank_capacity_ml'] as int?,
      lifetimeKm: row['lifetime_km']! as int,
      imageUrl: row['image_url'] as String?,
      isActive: row['is_active'] == 1,
      hasTag: row['has_tag'] == 1,
      tagSuffix: row['relation'] == 'driver'
          ? null
          : row['tag_suffix'] as String?,
      driverIds: readStringList(jsonDecode(row['driver_ids']! as String)),
      ownershipCategory: FuelEnumCodec.ownership(row['ownership_category']),
      ownershipRecordId: row['ownership_id'] as String?,
      updatedAt: DateTime.parse(row['updated_at']! as String),
    );
  }
}
