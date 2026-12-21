import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../domain/entities/car.dart';
import '../../domain/entities/station.dart';
import 'car_photo.dart';
import 'fuel_assets.dart';
import 'fuel_labels.dart';
import 'fuel_style.dart';
import 'icon_box.dart';

/// The car of the fueling (FR-012), in the prototype's green vehicle card
/// (`assigned_vehicle_card.dart`): the caption and the fuel chip on top, the
/// car picture, then the name and the plate. With no [car] yet it asks for
/// the tag tap (PU-013). The driver side of Fuel home uses it for a single
/// car I drive (FR-075), with its own [caption], the [ownerName] and an
/// [onTap].
class VehicleHeroCard extends StatelessWidget {
  const VehicleHeroCard({
    super.key,
    this.car,
    this.caption,
    this.ownerName,
    this.onTap,
  });

  final Car? car;

  /// Defaults to "Your assigned car".
  final String? caption;

  /// Shown under the name as "Owner: {name}".
  final String? ownerName;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final card = _card();
    final tap = onTap;
    if (tap == null) return card;
    return Semantics(
      button: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: tap,
        child: card,
      ),
    );
  }

  Widget _card() {
    final c = car;
    const white = TextStyle(fontFamily: FuelFont.family, color: Colors.white);
    final url = c?.imageUrl;
    return Container(
      key: const ValueKey('vehicle-hero'),
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 20),
      decoration: BoxDecoration(
        gradient: FuelColors.hero,
        borderRadius: BorderRadius.circular(FuelRadius.vehicle),
        boxShadow: FuelColors.heroShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              Text(
                caption ?? 'fuel.start.your_car'.tr(),
                style: white.copyWith(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w500,
                  color: Colors.white.withValues(alpha: 0.9),
                ),
              ),
              if (c?.fuelType != null)
                Container(
                  key: const ValueKey('fuel-chip'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(FuelRadius.pill),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          fuelTypeLabel(c!.fuelType!),
                          style: white.copyWith(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      const SizedBox(width: 5),
                      SvgPicture.asset(FuelAssets.fuel, width: 16, height: 16),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Center(
            child: SizedBox(
              width: 240,
              height: 85,
              child: url != null && url.isNotEmpty
                  ? CarPhoto(
                      url: url,
                      size: 240,
                      height: 85,
                      radius: 14,
                      fit: BoxFit.contain,
                    )
                  : SvgPicture.asset(
                      FuelAssets.carSide,
                      fit: BoxFit.contain,
                      excludeFromSemantics: true,
                    ),
            ),
          ),
          const SizedBox(height: 14),
          if (c == null)
            Text(
              'fuel.start.identify_car'.tr(),
              key: const ValueKey('identify-car'),
              textAlign: TextAlign.center,
              style: white.copyWith(fontSize: 17, fontWeight: FontWeight.w700),
            )
          else
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                Text(
                  '${c.brand} ${c.model}',
                  style: white.copyWith(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Container(
                  key: const ValueKey('plate-chip'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(FuelRadius.pill),
                  ),
                  child: Text(
                    c.licensePlate,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      fontFamily: FuelFont.family,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: FuelColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
          if (ownerName != null) ...[
            const SizedBox(height: 6),
            Text(
              'fuel.home.owned_by'.tr(namedArgs: {'name': ownerName!}),
              key: const ValueKey('hero-owner'),
              style: white.copyWith(
                fontSize: 13.5,
                color: Colors.white.withValues(alpha: 0.85),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// The station of an open session (FR-012).
class StationCard extends StatelessWidget {
  const StationCard({super.key, required this.station});

  final Station station;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: const ValueKey('station-card'),
      padding: const EdgeInsets.all(14),
      decoration: fuelCardDecoration(shadow: true),
      child: Row(
        children: [
          const IconBox.svg(FuelAssets.greenPin),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(station.name, style: FuelText.rowValue),
                Text(station.address, style: FuelText.rowLabel),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
