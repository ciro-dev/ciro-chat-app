import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../domain/entities/fuel_enums.dart';
import 'fuel_style.dart';

/// Over the camera after a suspected photo was thrown away (FR-090): point
/// the camera at the real dashboard or pump, and which try this is.
class SuspectedPhotoBanner extends StatelessWidget {
  const SuspectedPhotoBanner({
    super.key,
    required this.attempt,
    required this.step,
  });

  /// 1–3.
  final int attempt;
  final CaptureStep step;

  @override
  Widget build(BuildContext context) {
    final text = step == CaptureStep.pump
        ? 'fuel.capture.suspected_pump'.tr()
        : 'fuel.capture.suspected_dashboard'.tr();
    return Semantics(
      liveRegion: true,
      child: Container(
        key: const ValueKey('suspected-photo-banner'),
        padding: const EdgeInsets.fromLTRB(14, 11, 14, 11),
        decoration: BoxDecoration(
          color: FuelColors.error.withValues(alpha: 0.92),
          borderRadius: BorderRadius.circular(FuelRadius.iconBox),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Icon(
              Icons.screenshot_monitor_rounded,
              color: Colors.white,
              size: 22,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    text,
                    style: const TextStyle(
                      fontFamily: FuelFont.family,
                      color: Colors.white,
                      fontSize: 13.5,
                      height: 1.4,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'fuel.capture.suspected_try'.tr(
                      namedArgs: {'n': '$attempt', 'max': '3'},
                    ),
                    style: const TextStyle(
                      fontFamily: FuelFont.family,
                      color: Colors.white70,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// On a step's review when its photo looked like a photo of a screen
/// (FR-092): the fueling needs the owner's review before it is paid, or, on
/// the driver's own car, only that the photo looked like a screen.
class SuspectedPhotoNotice extends StatelessWidget {
  const SuspectedPhotoNotice({super.key, required this.ownerReview});

  final bool ownerReview;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('suspected-photo-notice'),
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: FuelColors.warningLight,
        borderRadius: BorderRadius.circular(FuelRadius.iconBox),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(
            Icons.screenshot_monitor_rounded,
            color: FuelColors.warning,
            size: 22,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              ownerReview
                  ? 'fuel.review.needs_owner'.tr()
                  : 'fuel.review.own_car_suspected'.tr(),
              style: const TextStyle(
                fontSize: 14,
                height: 1.5,
                color: FuelColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
