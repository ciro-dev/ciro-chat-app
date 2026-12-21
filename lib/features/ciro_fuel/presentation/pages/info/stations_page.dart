import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../family_allowance/presentation/widgets/last_updated_label.dart';
import '../../bloc/stations_cubit.dart';
import '../../widgets/fuel_assets.dart';
import '../../widgets/fuel_error_text.dart';
import '../../widgets/fuel_labels.dart';
import '../../widgets/fuel_page_text.dart';
import '../../widgets/fuel_style.dart';
import '../../widgets/icon_box.dart';

/// "350 m" below a kilometer, "1.2 km" above.
String stationDistanceLabel(int meters) => meters < 1000
    ? 'fuel.stations.distance_m'.tr(namedArgs: {'n': '$meters'})
    : 'fuel.stations.distance_km'.tr(
        namedArgs: {'n': (meters / 1000).toStringAsFixed(1)},
      );

/// Partner stations (FR-085): active ones, nearest first when the phone
/// shares its position, by name when it does not.
class StationsPage extends StatelessWidget {
  const StationsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: FuelColors.background,
      appBar: FuelAppBar(title: Text('fuel.stations.title'.tr())),
      body: FuelPageText(
        child: BlocBuilder<StationsCubit, StationsState>(
          builder: (context, state) {
            final cubit = context.read<StationsCubit>();
            return RefreshIndicator(
              onRefresh: cubit.refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: FuelSizes.page,
                children: [
                  if (!state.loaded)
                    const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else ...[
                    if (state.offline && state.syncedAt != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: LastUpdatedLabel(
                          key: const ValueKey('stations-last-updated'),
                          syncedAt: state.syncedAt,
                        ),
                      ),
                    if (state.entries.isEmpty &&
                        state.error != null &&
                        !state.offline)
                      Column(
                        key: const ValueKey('stations-error'),
                        children: [
                          FuelErrorText(
                            state.error!,
                            textAlign: TextAlign.center,
                          ),
                          TextButton(
                            key: const ValueKey('stations-retry'),
                            onPressed: cubit.refresh,
                            child: Text('fuel.common.retry'.tr()),
                          ),
                        ],
                      )
                    else if (state.entries.isEmpty)
                      Container(
                        key: const ValueKey('stations-empty'),
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: FuelColors.surface,
                          borderRadius: BorderRadius.circular(FuelRadius.card),
                        ),
                        child: Text(
                          'fuel.stations.empty'.tr(),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: FuelColors.textSecondary,
                          ),
                        ),
                      )
                    else ...[
                      if (state.locationResolved && !state.locationKnown)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            'fuel.stations.location_off'.tr(),
                            key: const ValueKey('stations-location-off'),
                            style: const TextStyle(
                              color: FuelColors.textSecondary,
                              height: 1.4,
                            ),
                          ),
                        ),
                      for (final e in state.entries) ...[
                        _StationTile(entry: e),
                        const SizedBox(height: 10),
                      ],
                    ],
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _StationTile extends StatelessWidget {
  const _StationTile({required this.entry});

  final StationEntry entry;

  @override
  Widget build(BuildContext context) {
    final s = entry.station;
    final types = [for (final t in s.fuelTypes) fuelTypeLabel(t)];
    return Container(
      key: ValueKey('station-${s.id}'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: FuelColors.surface,
        borderRadius: BorderRadius.circular(FuelRadius.card),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const IconBox.svg(FuelAssets.greenFuel),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  s.name,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (s.address.isNotEmpty)
                  Text(
                    s.address,
                    style: const TextStyle(color: FuelColors.textSecondary),
                  ),
                if (types.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 4),
                    child: Text(
                      types.join(' · '),
                      style: const TextStyle(
                        color: FuelColors.textSecondary,
                        fontSize: 13,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          if (entry.distanceM != null) ...[
            const SizedBox(width: 8),
            Text(
              stationDistanceLabel(entry.distanceM!),
              key: ValueKey('station-distance-${s.id}'),
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                color: FuelColors.primaryDark,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
