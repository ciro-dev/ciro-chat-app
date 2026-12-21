import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/utils/url_utils.dart';
import '../../data/datasources/fuel_evidence_cache_manager.dart';
import '../../domain/entities/fuel_enums.dart';
import 'fuel_style.dart';

/// The path part of an evidence photo for [step] (contracts §1.7).
String evidenceTypeOf(CaptureStep step) => switch (step) {
  CaptureStep.dashboardBefore => 'dashboard-before',
  CaptureStep.pump => 'pump',
  CaptureStep.dashboardAfter => 'dashboard-after',
};

String evidenceUrl(String verificationId, CaptureStep step) =>
    UrlUtils.resolveMediaUrl(
      '/payment-verification/${Uri.encodeComponent(verificationId)}'
      '/images/${evidenceTypeOf(step)}',
    );

/// One evidence photo through the evidence cache (JWT, emptied at logout).
class EvidenceImage extends StatelessWidget {
  const EvidenceImage({
    super.key,
    required this.verificationId,
    required this.step,
    this.height = 140,
    this.fit = BoxFit.cover,
  });

  final String verificationId;
  final CaptureStep step;
  final double? height;
  final BoxFit fit;

  /// Tests replace the image with a stand-in so the real cache manager (its
  /// timers, disk and network) never runs. It gets the resolved URL.
  @visibleForTesting
  static Widget Function(String url)? standIn;

  @override
  Widget build(BuildContext context) {
    final url = evidenceUrl(verificationId, step);
    final override = standIn;
    if (override != null) return override(url);
    final placeholder = Container(
      height: height,
      width: double.infinity,
      color: FuelColors.primaryLight,
      alignment: Alignment.center,
      child: const Icon(Icons.image_outlined, color: FuelColors.primary),
    );
    return CachedNetworkImage(
      imageUrl: url,
      cacheManager: getIt<FuelEvidenceCacheManager>(),
      cacheKey: 'evidence-$verificationId-${evidenceTypeOf(step)}',
      height: height,
      width: double.infinity,
      fit: fit,
      placeholder: (_, _) => placeholder,
      errorWidget: (_, _, _) => Container(
        height: height,
        width: double.infinity,
        color: FuelColors.primaryLight,
        alignment: Alignment.center,
        child: const Icon(
          Icons.broken_image_outlined,
          color: FuelColors.textSecondary,
        ),
      ),
    );
  }
}
