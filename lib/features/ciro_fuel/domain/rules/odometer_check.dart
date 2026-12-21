import '../entities/readings.dart';

class OdometerCheck {
  const OdometerCheck._();

  /// True when both readings exist and the odometer went down (FR-046).
  /// Skipped (false) when either step was skipped.
  static bool looksMisread(DashboardReading? before, DashboardReading? after) =>
      before != null && after != null && after.odometerKm < before.odometerKm;

  /// True when the reading is below the car's registered total kilometers
  /// (FR-049). An odometer never goes down, so it was misread (often part of
  /// the number) or it is another car's. `0` means not registered: no check.
  static bool belowRegistered(DashboardReading? reading, int? lifetimeKm) =>
      reading != null &&
      lifetimeKm != null &&
      lifetimeKm > 0 &&
      reading.odometerKm < lifetimeKm;
}
