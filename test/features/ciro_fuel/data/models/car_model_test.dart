import 'dart:convert';
import 'dart:io';

import 'package:ciro_chat_app/features/ciro_fuel/data/models/car_model.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> fixture() {
  final raw =
      jsonDecode(
            File(
              'test/features/ciro_fuel/data/models/fixtures/car_response.json',
            ).readAsStringSync(),
          )
          as Map<String, dynamic>;
  return Map<String, dynamic>.from(raw['data'] as Map);
}

void main() {
  test('reads every field', () {
    final car = CarModel.fromJson(fixture());
    expect(car.id, '665f1c2ab1c2d3e4f5a6b7c8');
    expect(car.ownerId, 'u-owner-1');
    expect(car.brand, 'Toyota');
    expect(car.model, 'Camry');
    expect(car.licensePlate, 'ABC1234');
    expect(car.vehicleCategory, VehicleCategory.sedan);
    expect(car.fuelType, FuelType.gasoline95);
    expect(car.tankCapacityMl, 60000);
    expect(car.lifetimeKm, 152000);
    expect(car.imageUrl, '/uploads/chat/camry.jpg');
    expect(car.isActive, isTrue);
    expect(car.hasTag, isTrue);
    expect(car.driverIds, ['u-driver-1']);
    expect(car.updatedAt.toUtc(), DateTime.utc(2026, 12, 1, 10));
    expect(car.canBeFueled, isTrue);
  });

  test('nfcId null or empty means no tag', () {
    expect(CarModel.fromJson({...fixture(), 'nfcId': null}).hasTag, isFalse);
    expect(CarModel.fromJson({...fixture(), 'nfcId': ''}).hasTag, isFalse);
  });

  test('a missing fuel type gives null and the car cannot be fueled', () {
    final car = CarModel.fromJson({...fixture(), 'fuelType': null});
    expect(car.fuelType, isNull);
    expect(car.canBeFueled, isFalse);
  });

  test('canBeFueled is false for each missing piece', () {
    expect(
      CarModel.fromJson({...fixture(), 'isActive': false}).canBeFueled,
      isFalse,
    );
    expect(
      CarModel.fromJson({...fixture(), 'nfcId': null}).canBeFueled,
      isFalse,
    );
    expect(
      CarModel.fromJson({...fixture(), 'tankCapacity': 0}).canBeFueled,
      isFalse,
    );
    expect(
      CarModel.fromJson({...fixture(), 'tankCapacity': null}).canBeFueled,
      isFalse,
    );
  });

  test('ownershipCategory works absent and present (B-17)', () {
    expect(CarModel.fromJson(fixture()).ownershipCategory, isNull);
    expect(
      CarModel.fromJson({
        ...fixture(),
        'ownershipCategory': 'family',
      }).ownershipCategory,
      OwnershipCategory.family,
    );
  });

  test('populated car (B-05) reads the owner and drivers', () {
    final car = CarModel.fromJson({
      ...fixture(),
      'ownerId': null,
      'driverIds': null,
      'owner': <dynamic, dynamic>{
        'id': 'u-owner-1',
        'name': 'Khaled',
        'avatarUrl': '/a.jpg',
      },
      'drivers': [
        <dynamic, dynamic>{'id': 'u-driver-1'},
      ],
    }, relation: CarRelation.driver);
    expect(car.relation, CarRelation.driver);
    expect(car.owner?.name, 'Khaled');
    expect(car.ownerId, 'u-owner-1');
    expect(car.driverIds, ['u-driver-1']);
  });

  test('cache row round-trips', () {
    final car = CarModel.fromJson({
      ...fixture(),
      'ownershipCategory': 'business',
    });
    expect(CarModel.fromRow(CarModel.toRow(car)), car);
  });

  group('tag suffix (FR-069)', () {
    test('the owner keeps only the last 4 characters, never the UID', () {
      final car = CarModel.fromJson(fixture());
      expect(car.tagSuffix, 'E6F7');
      final row = CarModel.toRow(car);
      expect(row['tag_suffix'], 'E6F7');
      expect(
        row.values.whereType<String>().any((v) => v.contains('04A2B3C4D5E6F7')),
        isFalse,
        reason: 'the full UID is never cached',
      );
      expect(CarModel.fromRow(row).tagSuffix, 'E6F7');
    });

    test('a driver never gets any part of the tag, even if one was sent', () {
      final car = CarModel.fromJson(fixture(), relation: CarRelation.driver);
      expect(car.tagSuffix, isNull);
      expect(CarModel.toRow(car)['tag_suffix'], isNull);
    });

    test('no tag means no suffix', () {
      expect(
        CarModel.fromJson({...fixture(), 'nfcId': null}).tagSuffix,
        isNull,
      );
    });
  });
}
