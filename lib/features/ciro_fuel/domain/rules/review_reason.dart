import '../entities/fuel_enums.dart';

/// The reason this app sends when it marks a session for the owner's review
/// (R47): `ciro:photo-suspected:<step>`. The app shows its own words for it;
/// any other reason gets neutral words, never the raw text (FR-008).
class ReviewReason {
  const ReviewReason._();

  static const prefix = 'ciro:photo-suspected:';

  static const _wire = {
    CaptureStep.dashboardBefore: 'dashboard-before',
    CaptureStep.pump: 'pump',
    CaptureStep.dashboardAfter: 'dashboard-after',
  };

  /// The reason for a suspected photo on [step].
  static String encode(CaptureStep step) => '$prefix${_wire[step]}';

  /// The step that looked like a photo, or `null` for any other reason.
  static CaptureStep? decode(String? reason) {
    if (reason == null || !reason.startsWith(prefix)) return null;
    final rest = reason.substring(prefix.length);
    for (final e in _wire.entries) {
      if (e.value == rest) return e.key;
    }
    return null;
  }
}
