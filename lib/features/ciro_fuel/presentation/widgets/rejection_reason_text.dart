import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../family_allowance/domain/entities/money.dart';
import '../../../family_allowance/presentation/widgets/money_text.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_session.dart';
import '../../domain/rules/liters_display.dart';
import 'fuel_labels.dart';
import 'fuel_style.dart';

String _fuel(FuelType? t) => t == null ? '' : fuelTypeLabel(t);

/// SAR with up to 3 decimals, from milli-SAR, without a double.
String _milliSar(int? milli) {
  if (milli == null) return '';
  return LitersDisplay.format(milli, decimals: milli % 10 == 0 ? 2 : 3);
}

String _halalas(int? halalas, String locale) =>
    halalas == null ? '' : formatMoney(Money(halalas), locale);

String _tank(int? ml) {
  if (ml == null) return '';
  return ml % 1000 == 0 ? '${ml ~/ 1000}' : LitersDisplay.format(ml);
}

/// The FR-053 message for [reason], filled with the values the server
/// returned for [session].
String rejectionMessage(
  RejectionReason reason,
  FuelSession session,
  String locale,
) {
  final sent = session.fuelType;
  final liters = session.litersMl == null
      ? ''
      : LitersDisplay.format(session.litersMl!);
  return 'fuel.reasons.${reason.name}'.tr(
    namedArgs: {
      'sent': _fuel(sent),
      'car': _fuel(session.carFuelTypeSnapshot),
      'fuel': _fuel(sent),
      'liters': liters,
      'tank': _tank(session.carTankCapacityMlSnapshot),
      'level': _tank(session.tankLevelMl),
      'price': _milliSar(session.unitPriceMilli),
      'published': _milliSar(session.publishedPriceMilli),
      'total': _halalas(session.totalHalalas, locale),
      'calculated': _halalas(session.calculatedTotalHalalas, locale),
    },
  );
}

/// Every rejection reason of the session, one line each (FR-053).
class RejectionReasonList extends StatelessWidget {
  const RejectionReasonList({super.key, required this.session});

  final FuelSession session;

  @override
  Widget build(BuildContext context) {
    final locale = context.locale.toString();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final r in session.rejectionReasons)
          Padding(
            key: ValueKey('reason-${r.name}'),
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(
                    Icons.error_outline,
                    size: 18,
                    color: FuelColors.error,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    rejectionMessage(r, session, locale),
                    style: const TextStyle(height: 1.4),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
