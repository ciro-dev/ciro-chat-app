import 'dart:ui' show Size;

import '../entities/readings.dart';
import '../entities/scan_progress.dart';
import 'guide_box.dart';

/// Reads the odometer (and D.T.E., and on step 1 the fuel gauge) from the
/// camera. The stream ends after the lock, or with an error when the
/// recognizer fails three frames in a row.
abstract interface class DashboardReader {
  /// [readQr] also looks for the car QR code in the locked frame, and
  /// [readGauge] reads the fuel gauge in every frame (dashboard-before only,
  /// FR-048). With [sideways] the phone is held on its side, top to the
  /// left: [box] is on the landscape layout, and the text is read turned
  /// that way (R53).
  Stream<ScanProgress<DashboardReading>> start(
    GuideBox box, {
    required Size previewSize,
    required bool readQr,
    bool readGauge = false,
    bool sideways = false,
    required String sessionId,
    required String step,
  });

  /// Cancels everything. Closes nothing it does not own and deletes no files.
  Future<void> stop();
}
