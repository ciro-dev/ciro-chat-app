import '../entities/fuel_estimate.dart';
import 'pump_checks.dart';

/// The space left in the tank and its price (PU-041, research R41): the
/// capacity minus the level picked at step 1, at the published price with the
/// backend's own rounding. `null` when an input is missing or the tank is
/// already full.
FuelEstimate? fuelEstimate(
  int? capacityMl,
  int? levelBeforeMl,
  int? priceMilli,
) {
  if (capacityMl == null || levelBeforeMl == null || priceMilli == null) {
    return null;
  }
  final expected = capacityMl - levelBeforeMl;
  if (expected <= 0) return null;
  return FuelEstimate(
    expectedMl: expected,
    amountHalalas: totalHalalasFor(expected, priceMilli),
  );
}
