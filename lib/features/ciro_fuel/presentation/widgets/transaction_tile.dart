import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';

import '../../../family_allowance/domain/entities/money.dart';
import '../../../family_allowance/presentation/widgets/money_text.dart';
import '../../domain/entities/transaction_item.dart';
import '../../domain/rules/liters_display.dart';
import 'car_photo.dart';
import 'fuel_labels.dart';
import 'fuel_style.dart';
import 'payment_status_chip.dart';

/// The car, driver and station names of a transaction, with the fallbacks a
/// row shows when a name is not cached.
String transactionCarLabel(TransactionItem item) {
  final car = item.car;
  return car == null
      ? 'fuel.history.unknown_car'.tr()
      : '${car.brand} ${car.model}';
}

String transactionDriverLabel(TransactionItem item) {
  if (item.driverIsOwner) return 'fuel.history.you'.tr();
  return item.driver?.name ?? 'fuel.history.unknown_driver'.tr();
}

String transactionStationLabel(TransactionItem item) =>
    item.station?.name ?? 'fuel.history.unknown_station'.tr();

/// One transaction in a list (real UI): the car photo, the car name, liters
/// and time, driver and station, then the amount and the payment status at
/// the end (FR-080, FR-051). [inCard] drops the row's own card, for rows
/// stacked inside one card with dividers.
class TransactionTile extends StatelessWidget {
  const TransactionTile({
    super.key,
    required this.item,
    required this.onTap,
    this.inCard = false,
  });

  final TransactionItem item;
  final VoidCallback onTap;
  final bool inCard;

  @override
  Widget build(BuildContext context) {
    final t = item.transaction;
    final locale = context.locale.toString();
    final when = DateFormat.yMMMd(
      locale,
    ).add_jm().format(t.createdAt.toLocal());
    const secondary = TextStyle(color: FuelColors.textSecondary, fontSize: 14);
    final row = Padding(
      padding: inCard
          ? const EdgeInsets.symmetric(vertical: 14)
          : const EdgeInsets.all(14),
      child: Row(
        children: [
          CarPhoto(
            url: item.car?.imageUrl,
            size: 76,
            height: 54,
            radius: 12,
            fit: BoxFit.contain,
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  transactionCarLabel(item),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                Text(
                  '${LitersDisplay.format(t.litersMl)} ${'fuel.common.liters'.tr()} · ${fuelTypeLabel(t.fuelType)} · $when',
                  style: secondary,
                ),
                Text(
                  '${transactionDriverLabel(item)} · ${transactionStationLabel(item)}',
                  style: secondary.copyWith(fontSize: 13),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          Flexible(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                MoneyText(
                  Money(t.amountHalalas),
                  textAlign: TextAlign.end,
                  style: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: FuelColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 4),
                PaymentStatusChip(t.status, inline: true),
              ],
            ),
          ),
        ],
      ),
    );
    if (inCard) {
      return Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: ValueKey('tx-tile-${t.id}'),
          onTap: onTap,
          child: row,
        ),
      );
    }
    return Material(
      color: FuelColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(FuelRadius.tile),
        side: const BorderSide(color: FuelColors.border),
      ),
      child: InkWell(
        key: ValueKey('tx-tile-${t.id}'),
        borderRadius: BorderRadius.circular(FuelRadius.tile),
        onTap: onTap,
        child: row,
      ),
    );
  }
}
