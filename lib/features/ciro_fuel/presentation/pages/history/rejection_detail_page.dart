import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../bloc/rejection_detail_cubit.dart';
import '../../widgets/fuel_error_text.dart';
import '../../widgets/fuel_page_text.dart';
import '../../widgets/fuel_style.dart';
import '../../widgets/rejection_reason_text.dart';

/// A rejected fueling: car, driver, station, date and time and every reason
/// (FR-053, FR-058).
class RejectionDetailPage extends StatelessWidget {
  const RejectionDetailPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: FuelColors.background,
      appBar: FuelAppBar(title: Text('fuel.rejection.title'.tr())),
      body: FuelPageText(
        child: BlocBuilder<RejectionDetailCubit, RejectionDetailState>(
          builder: (context, state) {
            final session = state.session;
            if (session == null) {
              if (state.loading) {
                return const Center(child: CircularProgressIndicator());
              }
              return Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (state.notFound)
                        Text(
                          'fuel.rejection.not_found'.tr(),
                          key: const ValueKey('rejection-not-found'),
                          textAlign: TextAlign.center,
                        )
                      else
                        FuelErrorText(
                          state.error!,
                          textAlign: TextAlign.center,
                        ),
                      if (!state.notFound)
                        TextButton(
                          key: const ValueKey('rejection-retry'),
                          onPressed: context.read<RejectionDetailCubit>().load,
                          child: Text('fuel.rejection.retry'.tr()),
                        ),
                    ],
                  ),
                ),
              );
            }
            final locale = context.locale.toString();
            final when = DateFormat.yMMMd(locale).add_jm().format(
              (session.completedAt ?? session.createdAt).toLocal(),
            );
            final car = state.car;
            return ListView(
              padding: FuelSizes.page,
              children: [
                Text(
                  'fuel.rejection.summary'.tr(),
                  key: const ValueKey('rejection-summary'),
                  style: const TextStyle(height: 1.4),
                ),
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: FuelColors.surface,
                    borderRadius: BorderRadius.circular(FuelRadius.card),
                  ),
                  child: Column(
                    children: [
                      _Row(
                        'fuel.rejection.car'.tr(),
                        car == null
                            ? 'fuel.history.unknown_car'.tr()
                            : '${car.brand} ${car.model}',
                      ),
                      _Row(
                        'fuel.rejection.driver'.tr(),
                        state.driver?.name ??
                            'fuel.history.unknown_driver'.tr(),
                      ),
                      _Row(
                        'fuel.rejection.station'.tr(),
                        state.station?.name ??
                            'fuel.history.unknown_station'.tr(),
                      ),
                      _Row('fuel.rejection.when'.tr(), when),
                    ],
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  'fuel.rejection.reasons'.tr(),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                RejectionReasonList(session: session),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row(this.label, this.value);

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: const TextStyle(color: FuelColors.textSecondary),
            ),
          ),
          Expanded(
            flex: 3,
            child: Text(
              value,
              textAlign: TextAlign.end,
              style: const TextStyle(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}
