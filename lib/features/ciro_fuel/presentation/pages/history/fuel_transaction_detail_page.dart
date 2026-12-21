import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../family_allowance/domain/entities/money.dart';
import '../../../../family_allowance/presentation/widgets/money_text.dart';
import '../../../domain/entities/fuel_enums.dart';
import '../../../domain/entities/transaction_item.dart';
import '../../../domain/rules/liters_display.dart';
import '../../bloc/fuel_transaction_detail_cubit.dart';
import '../../widgets/evidence_image.dart';
import '../../widgets/fuel_error_text.dart';
import '../../widgets/fuel_labels.dart';
import '../../widgets/fuel_page_text.dart';
import '../../widgets/fuel_style.dart';
import '../../widgets/payment_status_chip.dart';
import '../../widgets/transaction_tile.dart';
import 'evidence_viewer_page.dart';

/// One fueling as the owner sees it (FR-081): who, where, how much, the
/// readings and the three photos. `ocrRaw` is never shown.
class FuelTransactionDetailPage extends StatelessWidget {
  const FuelTransactionDetailPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: FuelColors.background,
      appBar: FuelAppBar(title: Text('fuel.history.detail_title'.tr())),
      body: FuelPageText(
        child:
            BlocBuilder<FuelTransactionDetailCubit, FuelTransactionDetailState>(
              builder: (context, state) {
                final item = state.item;
                if (item == null) {
                  if (state.error != null) {
                    return Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            FuelErrorText(
                              state.error!,
                              textAlign: TextAlign.center,
                            ),
                            TextButton(
                              key: const ValueKey('detail-retry'),
                              onPressed: context
                                  .read<FuelTransactionDetailCubit>()
                                  .refresh,
                              child: Text('fuel.common.retry'.tr()),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  return const Center(child: CircularProgressIndicator());
                }
                return RefreshIndicator(
                  onRefresh: context.read<FuelTransactionDetailCubit>().refresh,
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: FuelSizes.page,
                    children: [
                      _Summary(item: item),
                      const SizedBox(height: 16),
                      _Photos(state: state, item: item),
                    ],
                  ),
                );
              },
            ),
      ),
    );
  }
}

class _Summary extends StatelessWidget {
  const _Summary({required this.item});

  final TransactionItem item;

  @override
  Widget build(BuildContext context) {
    final t = item.transaction;
    final d = t.detail;
    final locale = context.locale.toString();
    final when = DateFormat.yMMMd(
      locale,
    ).add_jm().format(t.createdAt.toLocal());
    final car = item.car;
    final km = 'fuel.common.km'.tr();
    final price = d?.unitPriceMilli;
    final before = d?.readings.before;
    final after = d?.readings.after;
    final reason = t.failureReason;
    return Container(
      key: const ValueKey('detail-summary'),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: FuelColors.surface,
        borderRadius: BorderRadius.circular(FuelRadius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Row(
            'fuel.result.car'.tr(),
            Text(
              car == null
                  ? transactionCarLabel(item)
                  : '${car.brand} ${car.model} · ${car.licensePlate}',
            ),
          ),
          _Row('fuel.history.driver'.tr(), Text(transactionDriverLabel(item))),
          _Row('fuel.result.station'.tr(), Text(transactionStationLabel(item))),
          if (item.station != null && item.station!.address.isNotEmpty)
            _Row('fuel.stations.address'.tr(), Text(item.station!.address)),
          _Row('fuel.result.fuel'.tr(), Text(fuelTypeLabel(t.fuelType))),
          _Row(
            'fuel.result.liters'.tr(),
            Text(
              '${LitersDisplay.format(t.litersMl)} ${'fuel.common.liters'.tr()}',
            ),
          ),
          if (price != null)
            _Row(
              'fuel.result.price_per_liter'.tr(),
              price % 10 == 0
                  ? MoneyText(Money(price ~/ 10))
                  : Text(
                      '${LitersDisplay.format(price, decimals: 3)} ${'fuel.common.sar'.tr()}',
                    ),
            ),
          _Row(
            'fuel.result.total'.tr(),
            MoneyText(
              Money(t.amountHalalas),
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          _Row('fuel.result.when'.tr(), Text(when)),
          if (before?.odometerKm != null)
            _Row(
              'fuel.history.odometer_before'.tr(),
              Text('${before!.odometerKm} $km'),
            ),
          if (after?.odometerKm != null)
            _Row(
              'fuel.history.odometer_after'.tr(),
              Text('${after!.odometerKm} $km'),
            ),
          if (before?.dteKm != null)
            _Row('fuel.history.dte_before'.tr(), Text('${before!.dteKm} $km')),
          if (after?.dteKm != null)
            _Row('fuel.history.dte_after'.tr(), Text('${after!.dteKm} $km')),
          const Divider(height: 24),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: PaymentStatusChip(t.status),
          ),
          if (t.status == PaymentStatus.failed && reason != null) ...[
            const SizedBox(height: 8),
            Text(
              key: const ValueKey('failure-reason'),
              'fuel.history.reason_${reason.name}'.tr(),
              style: const TextStyle(color: FuelColors.error, height: 1.4),
            ),
          ],
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value);

  final String label;
  final Widget value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: const TextStyle(color: FuelColors.textSecondary),
          ),
        ),
        const SizedBox(width: 12),
        Flexible(
          child: DefaultTextStyle.merge(
            style: const TextStyle(fontWeight: FontWeight.w600),
            textAlign: TextAlign.end,
            child: value,
          ),
        ),
      ],
    ),
  );
}

class _Photos extends StatelessWidget {
  const _Photos({required this.state, required this.item});

  final FuelTransactionDetailState state;
  final TransactionItem item;

  String _title(CaptureStep s) => switch (s) {
    CaptureStep.dashboardBefore => 'fuel.history.photo_dashboard_before'.tr(),
    CaptureStep.pump => 'fuel.history.photo_pump'.tr(),
    CaptureStep.dashboardAfter => 'fuel.history.photo_dashboard_after'.tr(),
  };

  @override
  Widget build(BuildContext context) {
    final slots = state.slots;
    return Column(
      key: const ValueKey('photos-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'fuel.history.photos'.tr(),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 10),
        if (!state.hasDetail)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'fuel.history.photos_unavailable'.tr(),
              key: const ValueKey('photos-unavailable'),
              style: const TextStyle(
                color: FuelColors.textSecondary,
                height: 1.4,
              ),
            ),
          ),
        for (final slot in slots) ...[
          Container(
            key: ValueKey('photo-${slot.step.name}'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: FuelColors.surface,
              borderRadius: BorderRadius.circular(FuelRadius.card),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  _title(slot.step),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                if (slot.kind == EvidenceKind.photo)
                  GestureDetector(
                    key: ValueKey('photo-open-${slot.step.name}'),
                    onTap: () => Navigator.of(context).push(
                      MaterialPageRoute<void>(
                        builder: (_) => EvidenceViewerPage(
                          verificationId: item.transaction.verificationId,
                          step: slot.step,
                          title: _title(slot.step),
                        ),
                      ),
                    ),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(FuelRadius.iconBox),
                      child: EvidenceImage(
                        verificationId: item.transaction.verificationId,
                        step: slot.step,
                      ),
                    ),
                  )
                else
                  Text(
                    switch (slot.kind) {
                      EvidenceKind.skipped => 'fuel.history.photo_skipped'.tr(),
                      EvidenceKind.ownerEntered =>
                        'fuel.history.photo_owner_entered'.tr(),
                      _ => 'fuel.history.photo_missing'.tr(),
                    },
                    key: ValueKey('photo-note-${slot.step.name}'),
                    style: const TextStyle(color: FuelColors.textSecondary),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 10),
        ],
      ],
    );
  }
}
