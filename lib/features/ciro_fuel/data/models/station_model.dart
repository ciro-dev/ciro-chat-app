import 'dart:convert';

import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/station.dart';
import 'fuel_enum_codec.dart';
import 'fuel_json.dart';

class StationModel {
  StationModel._();

  /// `StationResponseDto`. `location.coordinates` is `[lng, lat]`.
  static Station fromJson(Map<String, dynamic> json) {
    final coords =
        (readMap(json['location'])?['coordinates'] as List?) ?? const [0, 0];
    return Station(
      id: readString(json['id']),
      name: readString(json['name']),
      address: readString(json['address']),
      lat: (readNum(coords.length > 1 ? coords[1] : 0) ?? 0).toDouble(),
      lng: (readNum(coords.isNotEmpty ? coords[0] : 0) ?? 0).toDouble(),
      fuelTypes: _types(json['fuelTypes']),
      isActive: readBool(json['isActive'], true),
    );
  }

  static Set<FuelType> _types(dynamic raw) => readStringList(
    raw,
  ).map(FuelEnumCodec.fuelType).whereType<FuelType>().toSet();

  static Map<String, Object?> toRow(Station s, {DateTime? syncedAt}) => {
    'id': s.id,
    'name': s.name,
    'address': s.address,
    'lat': s.lat,
    'lng': s.lng,
    'fuel_types': jsonEncode(
      s.fuelTypes.map(FuelEnumCodec.fuelTypeToWire).toList(),
    ),
    'is_active': s.isActive ? 1 : 0,
    'synced_at': (syncedAt ?? DateTime.now()).millisecondsSinceEpoch,
  };

  static Station fromRow(Map<String, Object?> row) => Station(
    id: row['id']! as String,
    name: row['name']! as String,
    address: row['address']! as String,
    lat: (row['lat']! as num).toDouble(),
    lng: (row['lng']! as num).toDouble(),
    fuelTypes: _types(jsonDecode(row['fuel_types']! as String)),
    isActive: row['is_active'] == 1,
  );

  static Map<String, dynamic> toCacheJson(Station s) => {
    'id': s.id,
    'name': s.name,
    'address': s.address,
    'location': {
      'type': 'Point',
      'coordinates': [s.lng, s.lat],
    },
    'fuelTypes': s.fuelTypes.map(FuelEnumCodec.fuelTypeToWire).toList(),
    'isActive': s.isActive,
  };
}
