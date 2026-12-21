import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../domain/entities/fuel_enums.dart';
import 'fuel_style.dart';

/// The plain label for a payment status (FR-051). Only `completed` says
/// "Paid".
String paymentStatusLabel(PaymentStatus status) =>
    'fuel.payment_status.${status.name}'.tr();

(Color, Color, IconData) _look(PaymentStatus status) => switch (status) {
  PaymentStatus.pending => (
    FuelColors.warning,
    FuelColors.warningLight,
    Icons.schedule_rounded,
  ),
  PaymentStatus.processing => (
    FuelColors.info,
    const Color(0xFFE6F0FA),
    Icons.sync_rounded,
  ),
  PaymentStatus.completed => (
    FuelColors.primary,
    FuelColors.primaryLight,
    Icons.check_rounded,
  ),
  PaymentStatus.failed => (
    FuelColors.error,
    FuelColors.errorLight,
    Icons.error_outline_rounded,
  ),
  PaymentStatus.canceled => (
    FuelColors.textSecondary,
    FuelColors.surfaceVariant,
    Icons.block_rounded,
  ),
};

/// The prototype's status pill on the receipt (PU-082): "Paid automatically"
/// with a check once completed; every other status keeps its own label and
/// colors. [inline] drops the background and keeps the plain labels, for
/// list rows.
class PaymentStatusChip extends StatelessWidget {
  const PaymentStatusChip(this.status, {super.key, this.inline = false});

  final PaymentStatus status;
  final bool inline;

  @override
  Widget build(BuildContext context) {
    final (color, background, icon) = _look(status);
    if (inline) {
      return KeyedSubtree(
        key: ValueKey('payment-${status.name}'),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: color),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                paymentStatusLabel(status),
                style: TextStyle(
                  color: color,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
        ),
      );
    }
    final label = status == PaymentStatus.completed
        ? 'fuel.result.paid_auto'.tr()
        : paymentStatusLabel(status);
    return Container(
      key: ValueKey('payment-${status.name}'),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 7),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(FuelRadius.pill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                fontFamily: FuelFont.family,
                color: color,
                fontSize: 13,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 5),
          Icon(icon, size: 16, color: color),
        ],
      ),
    );
  }
}
