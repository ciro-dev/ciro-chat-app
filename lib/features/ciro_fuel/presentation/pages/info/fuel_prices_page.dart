import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../family_allowance/domain/entities/money.dart';
import '../../../../family_allowance/presentation/widgets/last_updated_label.dart';
import '../../../../family_allowance/presentation/widgets/money_text.dart';
import '../../../domain/entities/fuel_enums.dart';
import '../../../domain/entities/fuel_failure.dart';
import '../../../domain/rules/liters_display.dart';
import '../../bloc/fuel_prices_cubit.dart';
import '../../widgets/fuel_error_text.dart';
import '../../widgets/fuel_labels.dart';
import '../../widgets/fuel_page_text.dart';
import '../../widgets/fuel_style.dart';

/// The published price per liter of each fuel type (FR-084).
class FuelPricesPage extends StatelessWidget {
  const FuelPricesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: FuelColors.background,
      appBar: FuelAppBar(title: Text('fuel.prices.title'.tr())),
      body: FuelPageText(
        child: BlocBuilder<FuelPricesCubit, FuelPricesState>(
          builder: (context, state) {
            final cubit = context.read<FuelPricesCubit>();
            final prices = state.prices;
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
                  else if (prices == null)
                    Column(
                      key: const ValueKey('prices-error'),
                      children: [
                        FuelErrorText(
                          state.error ?? FuelErrorCode.pricesUnavailable,
                          textAlign: TextAlign.center,
                        ),
                        TextButton(
                          key: const ValueKey('prices-retry'),
                          onPressed: cubit.refresh,
                          child: Text('fuel.common.retry'.tr()),
                        ),
                      ],
                    )
                  else ...[
                    for (final type in FuelType.values) ...[
                      _PriceTile(type: type, milli: prices.priceMilli[type]),
                      const SizedBox(height: 10),
                    ],
                    Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text(
                        key: const ValueKey('prices-updated'),
                        'fuel.prices.updated_at'.tr(
                          namedArgs: {
                            'when': DateFormat.yMMMd(
                              context.locale.toString(),
                            ).add_jm().format(prices.updatedAt.toLocal()),
                          },
                        ),
                        style: const TextStyle(color: FuelColors.textSecondary),
                      ),
                    ),
                    if (state.offline && state.syncedAt != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: LastUpdatedLabel(
                          key: const ValueKey('prices-last-synced'),
                          syncedAt: state.syncedAt,
                        ),
                      ),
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

class _PriceTile extends StatelessWidget {
  const _PriceTile({required this.type, required this.milli});

  final FuelType type;
  final int? milli;

  @override
  Widget build(BuildContext context) {
    final m = milli;
    return Container(
      key: ValueKey('price-${type.name}'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: FuelColors.surface,
        borderRadius: BorderRadius.circular(FuelRadius.card),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        children: [
          Text(
            fuelTypeLabel(type),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
          ),
          if (m == null)
            const Text('—')
          else
            DefaultTextStyle.merge(
              style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
              child: m % 10 == 0
                  ? MoneyText(Money(m ~/ 10))
                  : Text(
                      '${LitersDisplay.format(m, decimals: 3)} ${'fuel.common.sar'.tr()}',
                    ),
            ),
        ],
      ),
    );
  }
}
