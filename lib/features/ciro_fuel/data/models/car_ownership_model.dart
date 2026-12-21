import '../../domain/entities/fuel_enums.dart';
import 'fuel_enum_codec.dart';
import 'fuel_json.dart';

/// `CarOwnershipResponseDto` (R24): the category lived here before B-17.
class CarOwnershipRecord {
  const CarOwnershipRecord({
    required this.id,
    required this.ownerId,
    required this.carId,
    required this.category,
    required this.updatedAt,
  });

  final String id;
  final String ownerId;
  final String carId;
  final OwnershipCategory? category;
  final DateTime updatedAt;
}

class CarOwnershipModel {
  CarOwnershipModel._();

  static CarOwnershipRecord fromJson(Map<String, dynamic> json) {
    final carMap = readMap(json['car']);
    final ownerMap = readMap(json['owner']);
    return CarOwnershipRecord(
      id: readString(json['id']),
      ownerId: readString(json['ownerId'], readString(ownerMap?['id'])),
      carId: readString(
        json['carId'],
        readString(carMap?['id'], readString(json['car'])),
      ),
      category: FuelEnumCodec.ownership(json['category']),
      updatedAt:
          readDate(json['updatedAt']) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }

  /// A car can have several records; the newest `updatedAt` wins.
  static Map<String, CarOwnershipRecord> newestPerCar(
    Iterable<CarOwnershipRecord> records,
  ) {
    final out = <String, CarOwnershipRecord>{};
    for (final r in records) {
      final old = out[r.carId];
      if (old == null || r.updatedAt.isAfter(old.updatedAt)) out[r.carId] = r;
    }
    return out;
  }
}
