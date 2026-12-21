import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';

import '../../domain/entities/car.dart';
import '../../domain/entities/station.dart';
import 'car_photo.dart';
import 'fuel_assets.dart';
import 'fuel_labels.dart';
import 'fuel_style.dart';
import 'icon_box.dart';

/// The car and the station of a session in one compact card (resume banner,
/// result). With no car in the cache it shows a generic title (FR-012).
class SessionSummaryCard extends StatelessWidget {
  const SessionSummaryCard({super.key, this.car, this.station});

  final Car? car;
  final Station? station;

  @override
  Widget build(BuildContext context) {
    final c = car;
    final s = station;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: fuelCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CarPhoto(
                url: c?.imageUrl,
                size: 84,
                height: 60,
                radius: 14,
                fit: BoxFit.contain,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      c == null
                          ? 'fuel.start.car_unknown'.tr()
                          : '${c.brand} ${c.model}',
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (c != null) ...[
                      Text(
                        c.licensePlate,
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(color: FuelColors.textSecondary),
                      ),
                      if (c.fuelType != null)
                        Text(
                          fuelTypeLabel(c.fuelType!),
                          style: const TextStyle(
                            color: FuelColors.primary,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                    ],
                  ],
                ),
              ),
            ],
          ),
          if (s != null) ...[
            const Divider(height: 28),
            Row(
              children: [
                const IconBox.svg(
                  FuelAssets.pin,
                  size: 44,
                  radius: FuelRadius.headerButton,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        s.name,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      Text(
                        s.address,
                        style: const TextStyle(
                          fontSize: 13,
                          color: FuelColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
