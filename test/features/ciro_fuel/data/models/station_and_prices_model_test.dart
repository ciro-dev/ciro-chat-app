import 'dart:convert';
import 'dart:io';

import 'package:ciro_chat_app/features/ciro_fuel/data/models/fuel_prices_model.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/models/station_model.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:flutter_test/flutter_test.dart';

dynamic data(String name) => jsonDecode(
  File('test/features/ciro_fuel/data/models/fixtures/$name').readAsStringSync(),
)['data'];

void main() {
  test('stations: coordinates are [lng, lat], fuelTypes become a set', () {
    final list = (data('stations_response.json') as List)
        .map((e) => StationModel.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    expect(list, hasLength(2));
    expect(list[0].lng, 46.6753);
    expect(list[0].lat, 24.7136);
    expect(list[0].fuelTypes, {
      FuelType.gasoline91,
      FuelType.gasoline95,
      FuelType.diesel,
    });
    expect(list[0].isActive, isTrue);
    expect(list[1].isActive, isFalse);
  });

  test('station by id, and data: null', () {
    final s = StationModel.fromJson(
      Map<String, dynamic>.from(data('station_response.json') as Map),
    );
    expect(s.name, 'Ciro Station Olaya');
    expect(data('station_null_response.json'), isNull);
  });

  test('station row round-trips', () {
    final s = StationModel.fromJson(
      Map<String, dynamic>.from(data('station_response.json') as Map),
    );
    expect(StationModel.fromRow(StationModel.toRow(s)), s);
  });

  test('prices: all five become milli-SAR and updatedAt is parsed', () {
    final p = FuelPricesModel.fromJson(
      Map<String, dynamic>.from(data('fuel_prices_response.json') as Map),
    );
    expect(p.priceMilli, {
      FuelType.gasoline91: 2180,
      FuelType.gasoline95: 2330,
      FuelType.gasoline98: 2700,
      FuelType.diesel: 1660,
      FuelType.kerosene: 1040,
    });
    expect(p.updatedAt.toUtc(), DateTime.utc(2026, 12, 5, 8, 30));
    expect(p.halalasFor(FuelType.gasoline95), 233);
  });

  test('a missing price key leaves that fuel type out', () {
    final json = Map<String, dynamic>.from(
      data('fuel_prices_response.json') as Map,
    )..remove('diesel');
    final p = FuelPricesModel.fromJson(json);
    expect(p.priceMilli.containsKey(FuelType.diesel), isFalse);
    expect(p.halalasFor(FuelType.diesel), isNull);
  });

  test('a price that is not whole halalas gives null halalas', () {
    final p = FuelPricesModel.fromJson({
      'gasoline_95': 2.335,
      'updatedAt': '2026-12-05T00:00:00.000Z',
    });
    expect(p.priceMilli[FuelType.gasoline95], 2335);
    expect(p.halalasFor(FuelType.gasoline95), isNull);
  });

  test('prices round-trip through rows', () {
    final p = FuelPricesModel.fromJson(
      Map<String, dynamic>.from(data('fuel_prices_response.json') as Map),
    );
    expect(FuelPricesModel.fromRows(FuelPricesModel.toRows(p)), p);
  });
}
