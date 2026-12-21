import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/routing/app_router.dart';
import '../../../../family_allowance/presentation/widgets/last_updated_label.dart';
import '../../../domain/entities/fuel_enums.dart';
import '../../bloc/fuel_transactions_cubit.dart';
import '../../widgets/fuel_error_text.dart';
import '../../widgets/fuel_page_text.dart';
import '../../widgets/fuel_style.dart';
import '../../widgets/transaction_tile.dart';

/// The status chips: "Waiting" covers pending and processing (FR-051).
const _statusGroups = <String, Set<PaymentStatus>>{
  'paid': {PaymentStatus.completed},
  'waiting': {PaymentStatus.pending, PaymentStatus.processing},
  'failed': {PaymentStatus.failed},
  'canceled': {PaymentStatus.canceled},
};

/// The owner's history, newest first, with filters (FR-080).
class FuelTransactionsPage extends StatelessWidget {
  const FuelTransactionsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: FuelColors.background,
      appBar: FuelAppBar(title: Text('fuel.history.title'.tr())),
      body: FuelPageText(
        child: BlocBuilder<FuelTransactionsCubit, FuelTransactionsState>(
          builder: (context, state) {
            final cubit = context.read<FuelTransactionsCubit>();
            return RefreshIndicator(
              onRefresh: cubit.refresh,
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: FuelSizes.page,
                children: [
                  if (state.history.totalCount > 0 || !state.filter.isEmpty)
                    _Filters(state: state),
                  if (state.offline && state.syncedAt != null)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: LastUpdatedLabel(
                        key: const ValueKey('history-last-updated'),
                        syncedAt: state.syncedAt,
                      ),
                    ),
                  ..._body(context, state, cubit),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  List<Widget> _body(
    BuildContext context,
    FuelTransactionsState state,
    FuelTransactionsCubit cubit,
  ) {
    if (!state.loaded) {
      return const [
        Padding(
          padding: EdgeInsets.all(32),
          child: Center(child: CircularProgressIndicator()),
        ),
      ];
    }
    final failed = state.error != null && !state.offline;
    if (state.isEmpty && failed) {
      return [
        Column(
          key: const ValueKey('history-error'),
          children: [
            Text('fuel.history.load_error'.tr()),
            const SizedBox(height: 4),
            FuelErrorText(state.error!, textAlign: TextAlign.center),
            TextButton(
              key: const ValueKey('history-retry'),
              onPressed: cubit.refresh,
              child: Text('fuel.common.retry'.tr()),
            ),
          ],
        ),
      ];
    }
    if (state.isEmpty) {
      return [
        _Message(
          key: const ValueKey('history-empty'),
          icon: Icons.receipt_long_outlined,
          title: 'fuel.history.empty_title'.tr(),
          body: 'fuel.history.empty_body'.tr(),
        ),
      ];
    }
    if (state.noMatch) {
      return [
        _Message(
          key: const ValueKey('history-no-match'),
          icon: Icons.filter_alt_off_outlined,
          title: 'fuel.history.no_match_title'.tr(),
          body: 'fuel.history.no_match_body'.tr(),
          action: OutlinedButton(
            key: const ValueKey('no-match-clear'),
            onPressed: cubit.clearAll,
            child: Text('fuel.history.clear_all'.tr()),
          ),
        ),
      ];
    }
    return [
      for (final item in state.items) ...[
        TransactionTile(
          item: item,
          onTap: () => context.push(
            AppRouterName.fuelTransactionPath(item.transaction.id),
          ),
        ),
        const SizedBox(height: 10),
      ],
      if (failed)
        Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Column(
            key: const ValueKey('history-error'),
            children: [
              FuelErrorText(state.error!, textAlign: TextAlign.center),
              TextButton(
                key: const ValueKey('history-retry'),
                onPressed: cubit.refresh,
                child: Text('fuel.common.retry'.tr()),
              ),
            ],
          ),
        ),
    ];
  }
}

class _Filters extends StatelessWidget {
  const _Filters({required this.state});

  final FuelTransactionsState state;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<FuelTransactionsCubit>();
    final f = state.filter;
    final h = state.history;
    final locale = context.locale.toString();

    String? carName() {
      for (final c in h.cars) {
        if (c.id == f.carId) return '${c.brand} ${c.model}';
      }
      return f.carId == null ? null : 'fuel.history.unknown_car'.tr();
    }

    String? driverName() {
      for (final d in h.drivers) {
        if (d.id == f.driverId)
          return d.name ?? 'fuel.history.unknown_driver'.tr();
      }
      return f.driverId == null ? null : 'fuel.history.unknown_driver'.tr();
    }

    String monthName(DateTime m) =>
        DateFormat.yMMMM(locale).format(DateTime(m.year, m.month));

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              _PickChip(
                chipKey: 'filter-car',
                label: carName() ?? 'fuel.history.filter_car'.tr(),
                selected: f.carId != null,
                onTap: () => _pick<String>(
                  context,
                  title: 'fuel.history.filter_car'.tr(),
                  allLabel: 'fuel.history.all_cars'.tr(),
                  current: f.carId,
                  options: [
                    for (final c in h.cars)
                      (c.id, '${c.brand} ${c.model} · ${c.licensePlate}'),
                  ],
                  onPicked: cubit.setCar,
                ),
              ),
              _PickChip(
                chipKey: 'filter-driver',
                label: driverName() ?? 'fuel.history.filter_driver'.tr(),
                selected: f.driverId != null,
                onTap: () => _pick<String>(
                  context,
                  title: 'fuel.history.filter_driver'.tr(),
                  allLabel: 'fuel.history.all_drivers'.tr(),
                  current: f.driverId,
                  options: [
                    for (final d in h.drivers)
                      (d.id, d.name ?? 'fuel.history.unknown_driver'.tr()),
                  ],
                  onPicked: cubit.setDriver,
                ),
              ),
              _PickChip(
                chipKey: 'filter-month',
                label: f.month == null
                    ? 'fuel.history.filter_month'.tr()
                    : monthName(f.month!),
                selected: f.month != null,
                onTap: () => _pick<DateTime>(
                  context,
                  title: 'fuel.history.filter_month'.tr(),
                  allLabel: 'fuel.history.all_months'.tr(),
                  current: f.month,
                  options: [for (final m in h.months) (m, monthName(m))],
                  onPicked: cubit.setMonth,
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final e in _statusGroups.entries)
                FilterChip(
                  key: ValueKey('filter-status-${e.key}'),
                  label: Text('fuel.history.status_${e.key}'.tr()),
                  selected: f.statuses.containsAll(e.value),
                  onSelected: (_) => cubit.toggleStatuses(e.value),
                ),
            ],
          ),
          if (!f.isEmpty)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton(
                key: const ValueKey('clear-all'),
                onPressed: cubit.clearAll,
                child: Text('fuel.history.clear_all'.tr()),
              ),
            ),
        ],
      ),
    );
  }

  Future<void> _pick<T>(
    BuildContext context, {
    required String title,
    required String allLabel,
    required T? current,
    required List<(T, String)> options,
    required ValueChanged<T?> onPicked,
  }) async {
    final picked = await showModalBottomSheet<_Picked<T>>(
      context: context,
      builder: (ctx) => SafeArea(
        child: FuelPageText(
          child: ListView(
            shrinkWrap: true,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  title,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              ListTile(
                key: const ValueKey('pick-all'),
                title: Text(allLabel),
                trailing: current == null ? const Icon(Icons.check) : null,
                onTap: () => Navigator.pop(ctx, _Picked<T>(null)),
              ),
              for (final (value, label) in options)
                ListTile(
                  key: ValueKey('pick-$value'),
                  title: Text(label),
                  trailing: current == value ? const Icon(Icons.check) : null,
                  onTap: () => Navigator.pop(ctx, _Picked<T>(value)),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked != null) onPicked(picked.value);
  }
}

/// Tells "All" (a null value) from a dismissed sheet (no result).
class _Picked<T> {
  const _Picked(this.value);

  final T? value;
}

class _PickChip extends StatelessWidget {
  const _PickChip({
    required this.chipKey,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String chipKey;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ActionChip(
    key: ValueKey(chipKey),
    label: Text(label),
    avatar: Icon(selected ? Icons.check : Icons.arrow_drop_down, size: 18),
    backgroundColor: selected ? FuelColors.primaryLight : null,
    onPressed: onTap,
  );
}

class _Message extends StatelessWidget {
  const _Message({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    this.action,
  });

  final IconData icon;
  final String title;
  final String body;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(24),
    decoration: BoxDecoration(
      color: FuelColors.surface,
      borderRadius: BorderRadius.circular(FuelRadius.card),
    ),
    child: Column(
      children: [
        Icon(icon, size: 40, color: FuelColors.primary),
        const SizedBox(height: 8),
        Text(
          title,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          body,
          textAlign: TextAlign.center,
          style: const TextStyle(color: FuelColors.textSecondary, height: 1.4),
        ),
        if (action != null) ...[const SizedBox(height: 12), action!],
      ],
    ),
  );
}
