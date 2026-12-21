import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../family_allowance/domain/entities/money.dart';
import '../../../../family_allowance/presentation/widgets/money_text.dart';
import '../../../domain/entities/fuel_enums.dart';
import '../../../domain/entities/fuel_session.dart';
import '../../../domain/rules/liters_display.dart';
import '../../../domain/rules/review_reason.dart';
import '../../bloc/fuel_result_cubit.dart';
import '../../widgets/check_row.dart';
import '../../widgets/flow_header.dart';
import '../../widgets/fuel_assets.dart';
import '../../widgets/fuel_labels.dart';
import '../../widgets/fuel_style.dart';
import '../../widgets/icon_box.dart';
import '../../widgets/info_row.dart';
import '../../widgets/payment_status_chip.dart';
import '../../widgets/receipt_bank_card.dart';
import '../../widgets/rejection_reason_text.dart';
import '../../widgets/session_summary_card.dart';

/// The end of a session (FR-050 to FR-055): accepted with the live payment
/// status, rejected / payment failed with what to do next, or a manual check
/// waiting for the car owner (API.md §9.3). It follows [FuelResultCubit],
/// which follows the cache.
///
/// Accepted is the prototype's receipt (PU-080–PU-083): the header with the
/// date and time, the status pill, the static bank card with the amount
/// (data-model §7.4), "Paid to the station" once completed, the rows, and
/// **Back to home**. Close goes home too.
class FuelResultView extends StatelessWidget {
  const FuelResultView({
    super.key,
    required this.onStartAgain,
    required this.onHome,
  });

  final VoidCallback onStartAgain;
  final VoidCallback onHome;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<FuelResultCubit, FuelResultState>(
      builder: (context, state) {
        final session = state.session;
        final receipt = _isReceipt(state);
        final completed =
            receipt && state.paymentStatus == PaymentStatus.completed;
        return Column(
          children: [
            FlowHeader(
              title: completed
                  ? 'fuel.result.completed_header'.tr()
                  : 'fuel.result.header'.tr(),
              stepLabel: session == null ? null : _when(context, session),
              onClose: onHome,
            ),
            if (session == null)
              const Expanded(child: Center(child: CircularProgressIndicator()))
            else ...[
              Expanded(
                child: SingleChildScrollView(
                  padding: FuelSizes.page,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (state.offline)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            'fuel.result.offline_note'.tr(),
                            key: const ValueKey('result-offline'),
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontSize: 13,
                              color: FuelColors.textSecondary,
                            ),
                          ),
                        ),
                      if (state.awaitingOwner) ...[
                        _AwaitingOwner(
                          photoSuspected:
                              ReviewReason.decode(
                                session.ownerReview?.reason,
                              ) !=
                              null,
                        ),
                        const SizedBox(height: 16),
                        SessionSummaryCard(
                          car: state.started?.car,
                          station: state.started?.station,
                        ),
                      ] else if (receipt)
                        _Receipt(state: state, session: session)
                      else ...[
                        _FailedTitle(
                          title: state.isRejected
                              ? 'fuel.result.rejected_title'.tr()
                              : state.paymentFailed
                              ? 'fuel.result.failed_title'.tr()
                              : 'fuel.session.expired_title'.tr(),
                          rejected: !state.paymentFailed,
                        ),
                        const SizedBox(height: 16),
                        SessionSummaryCard(
                          car: state.started?.car,
                          station: state.started?.station,
                        ),
                        const SizedBox(height: 16),
                        if (state.isRejected)
                          _Rejected(session: session)
                        else if (state.paymentFailed)
                          _Details(state: state, session: session),
                        const SizedBox(height: 18),
                        _NextSteps(onStartAgain: onStartAgain),
                      ],
                    ],
                  ),
                ),
              ),
              Padding(
                padding: FuelSizes.bottomBar,
                child: _HomeButton(onPressed: onHome, filled: receipt),
              ),
            ],
          ],
        );
      },
    );
  }

  /// Accepted with a payment that hasn't failed: the receipt and its card
  /// (data-model §7.4). Nothing is charged otherwise.
  static bool _isReceipt(FuelResultState state) =>
      !state.awaitingOwner && state.isAccepted && !state.paymentFailed;

  /// "Today, 9:52" for today, else the date and time.
  static String _when(BuildContext context, FuelSession session) {
    final when = (session.completedAt ?? session.updatedAt).toLocal();
    final locale = context.locale.toString();
    final now = DateTime.now();
    final today =
        when.year == now.year && when.month == now.month && when.day == now.day;
    if (today) {
      return 'fuel.result.today_at'.tr(
        namedArgs: {'time': DateFormat.jm(locale).format(when)},
      );
    }
    return DateFormat.yMMMd(locale).add_jm().format(when);
  }
}

/// **Back to home**, the prototype's 56 px bottom button with the home icon.
/// Outlined under a failed outcome, where **Start again** leads.
class _HomeButton extends StatelessWidget {
  const _HomeButton({required this.onPressed, required this.filled});

  final VoidCallback onPressed;
  final bool filled;

  @override
  Widget build(BuildContext context) {
    final color = filled ? Colors.white : FuelColors.primary;
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(FuelRadius.button),
    );
    final child = Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Flexible(
          child: Text(
            'fuel.result.back_home'.tr(),
            textAlign: TextAlign.center,
            style: FuelText.button,
          ),
        ),
        const SizedBox(width: 8),
        SvgPicture.asset(
          FuelAssets.home,
          width: 20,
          height: 20,
          colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
        ),
      ],
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: FuelSizes.button),
      child: filled
          ? FilledButton(
              key: const ValueKey('result-home'),
              onPressed: onPressed,
              style: FilledButton.styleFrom(
                backgroundColor: FuelColors.primary,
                foregroundColor: color,
                minimumSize: const Size.fromHeight(FuelSizes.button),
                elevation: 0,
                shape: shape,
              ),
              child: child,
            )
          : OutlinedButton(
              key: const ValueKey('result-home'),
              onPressed: onPressed,
              style: OutlinedButton.styleFrom(
                backgroundColor: FuelColors.surface,
                foregroundColor: color,
                minimumSize: const Size.fromHeight(FuelSizes.button),
                side: const BorderSide(color: FuelColors.border),
                shape: shape,
              ),
              child: child,
            ),
    );
  }
}

/// Accepted: the pill, the card, "Paid to the station" once completed, and
/// the rows (PU-080–PU-082).
class _Receipt extends StatelessWidget {
  const _Receipt({required this.state, required this.session});

  final FuelResultState state;
  final FuelSession session;

  @override
  Widget build(BuildContext context) {
    final payment = state.payment;
    final total = payment?.amountHalalas ?? session.totalHalalas;
    final completed = payment?.status == PaymentStatus.completed;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Center(
          child: payment == null
              ? Container(
                  key: const ValueKey('payment-unknown'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 7,
                  ),
                  decoration: BoxDecoration(
                    color: FuelColors.surfaceVariant,
                    borderRadius: BorderRadius.circular(FuelRadius.pill),
                  ),
                  child: Text(
                    'fuel.result.checking'.tr(),
                    style: const TextStyle(
                      fontFamily: FuelFont.family,
                      fontSize: 13,
                      color: FuelColors.textSecondary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
              : PaymentStatusChip(payment.status),
        ),
        const SizedBox(height: 20),
        if (total != null) ...[
          ReceiptBankCard(amountHalalas: total),
          const SizedBox(height: 26),
        ],
        Text(
          completed
              ? 'fuel.result.paid_to_station'.tr()
              : 'fuel.result.accepted_title'.tr(),
          key: const ValueKey('result-title'),
          style: FuelText.receiptTitle,
        ),
        const SizedBox(height: 14),
        _ReceiptRows(state: state, session: session, total: total),
      ],
    );
  }
}

/// The receipt's rows: the prototype's liters, price per liter, "Source of
/// amount" and "Authorization amount" (PU-082), with the car, station and
/// fuel FR-050 asks for. No row says which card was debited (PU-081).
class _ReceiptRows extends StatelessWidget {
  const _ReceiptRows({
    required this.state,
    required this.session,
    required this.total,
  });

  final FuelResultState state;
  final FuelSession session;
  final int? total;

  @override
  Widget build(BuildContext context) {
    final car = state.started?.car;
    final station = state.started?.station;
    return RowsCard(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 4),
      children: [
        if (car != null)
          InfoRow(
            label: 'fuel.result.car'.tr(),
            value: '${car.brand} ${car.model}',
          ),
        if (station != null)
          InfoRow(label: 'fuel.result.station'.tr(), value: station.name),
        if (session.fuelType != null)
          InfoRow(
            label: 'fuel.result.fuel'.tr(),
            value: fuelTypeLabel(session.fuelType!),
          ),
        ..._litersAndPrice(session),
        InfoRow(
          label: 'fuel.result.source'.tr(),
          value: 'fuel.result.owner_card'.tr(),
        ),
        if (total != null)
          InfoRow(
            key: const ValueKey('result-amount'),
            label: 'fuel.result.authorization'.tr(),
            value: '',
            valueWidget: MoneyText(Money(total!), textAlign: TextAlign.end),
          ),
      ],
    );
  }
}

/// Liters at the server's display rule, and the price per liter.
List<Widget> _litersAndPrice(FuelSession session) {
  final price = session.unitPriceMilli;
  return [
    if (session.litersMl != null)
      InfoRow(
        label: 'fuel.result.liters'.tr(),
        value: '',
        valueWidget: Text(
          '${LitersDisplay.format(session.litersMl!)} ${'fuel.common.liters'.tr()}',
          key: const ValueKey('result-liters'),
          textAlign: TextAlign.end,
        ),
      ),
    if (price != null)
      InfoRow(
        label: 'fuel.result.price_per_liter'.tr(),
        value: '',
        valueWidget: price % 10 == 0
            ? MoneyText(Money(price ~/ 10), textAlign: TextAlign.end)
            : Text(
                '${LitersDisplay.format(price, decimals: 3)} ${'fuel.common.sar'.tr()}',
                textAlign: TextAlign.end,
              ),
      ),
  ];
}

/// Manual verification: the car owner reads the pump photo and decides
/// within 10 minutes. The screen polls until then. [photoSuspected]: the
/// session was marked because a photo looked like a screen (FR-093), not
/// because the driver asked.
class _AwaitingOwner extends StatelessWidget {
  const _AwaitingOwner({this.photoSuspected = false});

  final bool photoSuspected;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('awaiting-owner'),
      children: [
        const IconBox(
          Icons.hourglass_top_rounded,
          size: 76,
          radius: 38,
          color: FuelColors.warning,
          background: FuelColors.warningLight,
        ),
        const SizedBox(height: 12),
        Text(
          'fuel.result.awaiting_owner_title'.tr(),
          key: const ValueKey('result-title'),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 8),
        Text(
          photoSuspected
              ? 'fuel.result.awaiting_owner_photo_body'.tr()
              : 'fuel.result.awaiting_owner_body'.tr(),
          textAlign: TextAlign.center,
          style: const TextStyle(color: FuelColors.textSecondary, height: 1.5),
        ),
        const SizedBox(height: 16),
        const SizedBox(
          width: 22,
          height: 22,
          child: CircularProgressIndicator(strokeWidth: 2.5),
        ),
      ],
    );
  }
}

class _FailedTitle extends StatelessWidget {
  const _FailedTitle({required this.title, required this.rejected});

  final String title;
  final bool rejected;

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        IconBox(
          rejected ? Icons.close_rounded : Icons.error_outline_rounded,
          size: 76,
          radius: 38,
          color: FuelColors.error,
          background: FuelColors.errorLight,
        ),
        const SizedBox(height: 12),
        Text(
          title,
          key: const ValueKey('result-title'),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800),
        ),
      ],
    );
  }
}

class _Rejected extends StatelessWidget {
  const _Rejected({required this.session});

  final FuelSession session;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: fuelCardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'fuel.result.reasons_title'.tr(),
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          RejectionReasonList(session: session),
        ],
      ),
    );
  }
}

/// The fueling details under a failed payment: what was read, when, the
/// amount that was not charged, and the payment's own status.
class _Details extends StatelessWidget {
  const _Details({required this.state, required this.session});

  final FuelResultState state;
  final FuelSession session;

  @override
  Widget build(BuildContext context) {
    final payment = state.payment;
    final when = (session.completedAt ?? session.updatedAt).toLocal();
    final total = payment?.amountHalalas ?? session.totalHalalas;
    return RowsCard(
      children: [
        if (session.fuelType != null)
          InfoRow(
            label: 'fuel.result.fuel'.tr(),
            value: fuelTypeLabel(session.fuelType!),
          ),
        ..._litersAndPrice(session),
        InfoRow(
          label: 'fuel.result.when'.tr(),
          value: DateFormat.yMMMd(
            context.locale.toString(),
          ).add_jm().format(when),
        ),
        if (total != null)
          InfoRow(
            label: 'fuel.result.amount'.tr(),
            value: '',
            valueWidget: MoneyText(Money(total), textAlign: TextAlign.end),
          ),
        if (payment != null)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: PaymentStatusChip(payment.status),
            ),
          ),
      ],
    );
  }
}

class _NextSteps extends StatelessWidget {
  const _NextSteps({required this.onStartAgain});

  final VoidCallback onStartAgain;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: FuelColors.warningLight,
            borderRadius: BorderRadius.circular(FuelRadius.tile),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'fuel.result.no_payment'.tr(),
                key: const ValueKey('no-payment'),
                style: const TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  height: 1.5,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'fuel.result.pay_another_way'.tr(),
                style: const TextStyle(height: 1.5),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        FilledButton.icon(
          key: const ValueKey('start-again'),
          onPressed: onStartAgain,
          icon: const Icon(Icons.refresh_rounded),
          label: Text('fuel.result.start_again'.tr()),
        ),
        const SizedBox(height: 6),
        Text(
          'fuel.result.start_again_note'.tr(),
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 13, color: FuelColors.textSecondary),
        ),
      ],
    );
  }
}
