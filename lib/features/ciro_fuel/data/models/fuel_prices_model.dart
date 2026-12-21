import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_prices.dart';
import 'fuel_enum_codec.dart';
import 'fuel_json.dart';
import 'fuel_units.dart';

class FuelPricesModel {
  FuelPricesModel._();

  /// `GET /fuel-prices`. A missing price key leaves that fuel type out.
  static FuelPrices fromJson(Map<String, dynamic> json) {
    final prices = <FuelType, int>{};
    for (final t in FuelType.values) {
      final v = readNum(json[FuelEnumCodec.fuelTypeToWire(t)]);
      if (v != null) prices[t] = FuelUnits.milliFromSar(v);
    }
    return FuelPrices(
      priceMilli: prices,
      updatedAt:
          readDate(json['updatedAt']) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }

  static List<Map<String, Object?>> toRows(
    FuelPrices p, {
    DateTime? syncedAt,
  }) => [
    for (final e in p.priceMilli.entries)
      {
        'fuel_type': FuelEnumCodec.fuelTypeToWire(e.key),
        'price_milli': e.value,
        'updated_at': p.updatedAt.toUtc().toIso8601String(),
        'synced_at': (syncedAt ?? DateTime.now()).millisecondsSinceEpoch,
      },
  ];

  static FuelPrices? fromRows(List<Map<String, Object?>> rows) {
    if (rows.isEmpty) return null;
    final prices = <FuelType, int>{};
    DateTime? updated;
    for (final r in rows) {
      final t = FuelEnumCodec.fuelType(r['fuel_type']);
      if (t == null) continue;
      prices[t] = r['price_milli']! as int;
      updated = DateTime.tryParse(r['updated_at']! as String);
    }
    if (prices.isEmpty) return null;
    return FuelPrices(
      priceMilli: prices,
      updatedAt: updated ?? DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }
}
