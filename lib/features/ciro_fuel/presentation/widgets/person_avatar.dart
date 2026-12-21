import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../core/utils/url_utils.dart';
import 'fuel_style.dart';

/// A person's photo, or their first letter when there is none.
class PersonAvatar extends StatelessWidget {
  const PersonAvatar({super.key, this.name, this.url, this.size = 44});

  final String? name;
  final String? url;
  final double size;

  @override
  Widget build(BuildContext context) {
    final resolved = UrlUtils.resolveMediaUrl(url);
    final initial = (name ?? '').trim().isEmpty
        ? null
        : (name!.trim().characters.first).toUpperCase();
    final fallback = Container(
      width: size,
      height: size,
      color: FuelColors.primaryLight,
      alignment: Alignment.center,
      child: initial == null
          ? Icon(
              Icons.person_outline,
              size: size * 0.55,
              color: FuelColors.primary,
            )
          : Text(
              initial,
              style: TextStyle(
                fontSize: size * 0.45,
                fontWeight: FontWeight.w700,
                color: FuelColors.primaryDark,
              ),
            ),
    );
    return ClipOval(
      child: resolved.isEmpty
          ? fallback
          : CachedNetworkImage(
              imageUrl: resolved,
              width: size,
              height: size,
              fit: BoxFit.cover,
              placeholder: (_, _) => fallback,
              errorWidget: (_, _, _) => fallback,
            ),
    );
  }
}
