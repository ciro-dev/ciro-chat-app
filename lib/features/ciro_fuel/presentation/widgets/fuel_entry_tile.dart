import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_router.dart';
import 'fuel_style.dart';

/// "Ciro Fuel" entry on the wallet home (FR-001).
class FuelEntryTile extends StatelessWidget {
  const FuelEntryTile({super.key});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: FuelColors.surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        key: const ValueKey('fuel-entry-tile'),
        borderRadius: BorderRadius.circular(16),
        onTap: () => context.push(AppRouterName.fuelHome),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: FuelColors.primaryLight,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Icon(
                  Icons.local_gas_station_outlined,
                  color: FuelColors.primary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'fuel.common.title'.tr(),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: FuelColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'fuel.common.entry_subtitle'.tr(),
                      style: const TextStyle(
                        fontSize: 13,
                        color: FuelColors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: FuelColors.textSecondary),
            ],
          ),
        ),
      ),
    );
  }
}
