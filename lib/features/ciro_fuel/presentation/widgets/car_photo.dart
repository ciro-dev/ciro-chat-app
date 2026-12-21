import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/utils/url_utils.dart';
import 'fuel_assets.dart';

/// A car photo through `CachedNetworkImage`, or a car icon when there is none.
/// [size] is the width; [height] defaults to it (a square).
class CarPhoto extends StatelessWidget {
  const CarPhoto({
    super.key,
    this.url,
    this.size = 56,
    this.height,
    this.radius = 12,
    this.fit = BoxFit.cover,
  });

  final String? url;
  final double size;
  final double? height;
  final double radius;
  final BoxFit fit;

  @override
  Widget build(BuildContext context) {
    final resolved = UrlUtils.resolveMediaUrl(url);
    final h = height ?? size;
    final placeholder = Container(
      width: size,
      height: h,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFFF5F8FA), Color(0xFFE9EFF3)],
        ),
      ),
      // The generic sedan, never a real car model (PU-005).
      alignment: Alignment.center,
      padding: EdgeInsets.all((h < size ? h : size) * 0.12),
      child: SvgPicture.asset(FuelAssets.carSide, fit: BoxFit.contain),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: resolved.isEmpty
          ? placeholder
          : CachedNetworkImage(
              imageUrl: resolved,
              width: size,
              height: h,
              fit: fit,
              placeholder: (_, _) => placeholder,
              errorWidget: (_, _, _) => placeholder,
            ),
    );
  }
}
