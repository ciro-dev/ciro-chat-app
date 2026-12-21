import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/routing/app_router.dart';
import '../../../domain/entities/car.dart';
import '../../../domain/entities/fuel_enums.dart';
import '../../../domain/entities/person.dart';
import '../../../domain/entities/transaction_item.dart';
import '../../../domain/rules/liters_display.dart';
import '../../bloc/car_detail_cubit.dart';
import '../../widgets/car_photo.dart';
import '../../widgets/driver_tile.dart';
import '../../widgets/fuel_assets.dart';
import '../../widgets/fuel_error_text.dart';
import '../../widgets/fuel_labels.dart';
import '../../widgets/fuel_page_text.dart';
import '../../widgets/fuel_style.dart';
import '../../widgets/info_row.dart';
import '../../widgets/transaction_tile.dart';

/// One car: its details, its category, and Edit / Delete for the owner.
/// A driver sees the same page read-only (FR-068).
class CarDetailPage extends StatelessWidget {
  const CarDetailPage({super.key});

  Future<void> _confirmDelete(BuildContext context) async {
    final cubit = context.read<CarDetailCubit>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('fuel.cars.detail.delete_title'.tr()),
        content: Text('fuel.cars.detail.delete_body'.tr()),
        actions: [
          TextButton(
            key: const ValueKey('delete-cancel'),
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('fuel.common.cancel'.tr()),
          ),
          TextButton(
            key: const ValueKey('delete-confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: FuelColors.error),
            child: Text('fuel.cars.detail.delete_confirm'.tr()),
          ),
        ],
      ),
    );
    if (ok == true) await cubit.delete();
  }

  Future<void> _confirmUnpair(BuildContext context) async {
    final cubit = context.read<CarDetailCubit>();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('fuel.cars.tag.unpair_title'.tr()),
        content: Text('fuel.cars.tag.unpair_body'.tr()),
        actions: [
          TextButton(
            key: const ValueKey('unpair-cancel'),
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('fuel.common.cancel'.tr()),
          ),
          TextButton(
            key: const ValueKey('unpair-confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: FuelColors.error),
            child: Text('fuel.cars.tag.unpair_confirm'.tr()),
          ),
        ],
      ),
    );
    if (ok == true) await cubit.unpairTag();
  }

  Future<void> _confirmRemove(BuildContext context, DriverEntry d) async {
    final cubit = context.read<CarDetailCubit>();
    final name = d.person.name ?? 'fuel.drivers.unknown'.tr();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('fuel.drivers.remove_title'.tr()),
        content: Text('fuel.drivers.remove_body'.tr(namedArgs: {'name': name})),
        actions: [
          TextButton(
            key: const ValueKey('remove-cancel'),
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('fuel.common.cancel'.tr()),
          ),
          TextButton(
            key: const ValueKey('remove-confirm'),
            onPressed: () => Navigator.pop(ctx, true),
            style: TextButton.styleFrom(foregroundColor: FuelColors.error),
            child: Text('fuel.drivers.remove_confirm'.tr()),
          ),
        ],
      ),
    );
    if (ok == true) await cubit.removeDriver(d.person.id);
  }

  Future<void> _pickCategory(BuildContext context, Car car) async {
    final cubit = context.read<CarDetailCubit>();
    final picked = await showModalBottomSheet<OwnershipCategory>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final c in OwnershipCategory.values)
              ListTile(
                key: ValueKey('category-${c.name}'),
                title: Text(ownershipLabel(c)),
                trailing: car.ownershipCategory == c
                    ? const Icon(Icons.check, color: FuelColors.primary)
                    : null,
                onTap: () => Navigator.pop(ctx, c),
              ),
          ],
        ),
      ),
    );
    if (picked != null) await cubit.changeCategory(picked);
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<CarDetailCubit, CarDetailState>(
      listenWhen: (a, b) =>
          (!a.deleted && b.deleted) || (!a.unpaired && b.unpaired),
      listener: (context, state) {
        if (!state.deleted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('fuel.cars.tag.unpaired'.tr())),
          );
          return;
        }
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('fuel.cars.detail.deleted'.tr())),
        );
        if (context.canPop()) {
          context.pop();
        } else {
          context.go(AppRouterName.fuelHome);
        }
      },
      builder: (context, state) {
        final car = state.car;
        return Scaffold(
          backgroundColor: FuelColors.background,
          appBar: FuelAppBar(
            title: Text(
              car == null
                  ? 'fuel.common.title'.tr()
                  : '${car.brand} ${car.model}',
            ),
          ),
          body: FuelPageText(
            child: car == null
                ? Center(
                    child: state.error != null
                        ? Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              FuelErrorText(state.error!),
                              TextButton(
                                key: const ValueKey('detail-retry'),
                                onPressed: context
                                    .read<CarDetailCubit>()
                                    .refresh,
                                child: Text('fuel.common.retry'.tr()),
                              ),
                            ],
                          )
                        : const CircularProgressIndicator(),
                  )
                : _Body(
                    car: car,
                    state: state,
                    onChangeCategory: () => _pickCategory(context, car),
                    onEdit: () async {
                      await context.push<Car>(
                        AppRouterName.fuelCarEditPath(car.id),
                      );
                    },
                    onDelete: () => _confirmDelete(context),
                    // Pairing scans the tag on the edit form (FR-069).
                    onPairTag: () async {
                      await context.push<Car>(
                        AppRouterName.fuelCarEditPath(car.id),
                      );
                    },
                    onUnpairTag: () => _confirmUnpair(context),
                    onRemoveDriver: (d) => _confirmRemove(context, d),
                    onInvite: () =>
                        context.push(AppRouterName.fuelCarInvitePath(car.id)),
                  ),
          ),
        );
      },
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({
    required this.car,
    required this.state,
    required this.onChangeCategory,
    required this.onEdit,
    required this.onDelete,
    required this.onPairTag,
    required this.onUnpairTag,
    required this.onRemoveDriver,
    required this.onInvite,
  });

  final Car car;
  final CarDetailState state;
  final VoidCallback onChangeCategory;
  final VoidCallback onEdit;
  final VoidCallback onDelete;
  final VoidCallback onPairTag;
  final VoidCallback onUnpairTag;
  final void Function(DriverEntry) onRemoveDriver;
  final VoidCallback onInvite;

  @override
  Widget build(BuildContext context) {
    final isOwner = state.isOwner;
    final tank = car.tankCapacityMl;
    return ListView(
      padding: FuelSizes.page,
      children: [
        Center(child: CarPhoto(url: car.imageUrl, size: 160, radius: 20)),
        const SizedBox(height: 16),
        _TagBanner(
          car,
          owner: isOwner,
          busy: state.busy,
          onPair: onPairTag,
          onUnpair: onUnpairTag,
        ),
        const SizedBox(height: 8),
        InfoRow(label: 'fuel.cars.detail.plate'.tr(), value: car.licensePlate),
        InfoRow(
          label: 'fuel.cars.vehicle_category'.tr(),
          value: vehicleCategoryLabel(car.vehicleCategory),
        ),
        InfoRow(
          label: 'fuel.cars.detail.fuel_type'.tr(),
          value: car.fuelType == null ? '—' : fuelTypeLabel(car.fuelType!),
        ),
        InfoRow(
          label: 'fuel.cars.detail.tank'.tr(),
          value: tank == null
              ? '—'
              : '${LitersDisplay.format(tank)} ${'fuel.common.liters'.tr()}',
        ),
        InfoRow(
          label: 'fuel.cars.detail.km'.tr(),
          value: '${car.lifetimeKm} ${'fuel.common.km'.tr()}',
        ),
        if (!isOwner && car.owner?.name != null)
          InfoRow(
            label: 'fuel.cars.detail.owner'.tr(),
            value: car.owner!.name!,
          ),
        if (isOwner)
          InfoRow(
            label: 'fuel.cars.detail.category'.tr(),
            value: car.ownershipCategory == null
                ? '—'
                : ownershipLabel(car.ownershipCategory!),
            // Wraps at large text sizes instead of overflowing.
            valueWidget: Wrap(
              alignment: WrapAlignment.end,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  car.ownershipCategory == null
                      ? '—'
                      : ownershipLabel(car.ownershipCategory!),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                TextButton(
                  key: const ValueKey('change-category'),
                  onPressed: state.busy ? null : onChangeCategory,
                  child: Text('fuel.cars.detail.change'.tr()),
                ),
              ],
            ),
          ),
        if (state.error != null) ...[
          const SizedBox(height: 8),
          FuelErrorText(state.error!),
        ],
        if (isOwner) ...[
          const SizedBox(height: 20),
          _DriversSection(
            state: state,
            onRemove: onRemoveDriver,
            onInvite: onInvite,
          ),
        ],
        if (isOwner) ...[
          const SizedBox(height: 20),
          _RecentSection(carId: car.id, items: state.recent),
        ],
        const SizedBox(height: 20),
        if (isOwner) ...[
          FilledButton(
            key: const ValueKey('car-edit'),
            onPressed: state.busy ? null : onEdit,
            child: Text('fuel.cars.detail.edit'.tr()),
          ),
          const SizedBox(height: 8),
          OutlinedButton(
            key: const ValueKey('car-delete'),
            onPressed: state.busy ? null : onDelete,
            style: OutlinedButton.styleFrom(foregroundColor: FuelColors.error),
            child: Text('fuel.cars.detail.delete'.tr()),
          ),
        ] else
          Container(
            key: const ValueKey('read-only'),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: FuelColors.primaryLight,
              borderRadius: BorderRadius.circular(FuelRadius.iconBox),
            ),
            child: Text('fuel.cars.detail.read_only'.tr()),
          ),
      ],
    );
  }
}

/// The newest fuelings of this car and the way to the full history (FR-067).
class _RecentSection extends StatelessWidget {
  const _RecentSection({required this.carId, required this.items});

  final String carId;
  final List<TransactionItem> items;

  @override
  Widget build(BuildContext context) {
    return Column(
      key: const ValueKey('recent-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'fuel.history.recent'.tr(),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 10),
        if (items.isEmpty)
          Text(
            'fuel.history.car_empty'.tr(),
            key: const ValueKey('recent-empty'),
            style: const TextStyle(color: FuelColors.textSecondary),
          )
        else
          for (final i in items) ...[
            TransactionTile(
              item: i,
              onTap: () => context.push(
                AppRouterName.fuelTransactionPath(i.transaction.id),
              ),
            ),
            const SizedBox(height: 10),
          ],
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            key: const ValueKey('full-history'),
            onPressed: () =>
                context.push(AppRouterName.fuelTransactionsPath(carId: carId)),
            child: Text('fuel.history.full_history'.tr()),
          ),
        ),
      ],
    );
  }
}

/// Whether the car can be fueled, and for the owner its tag (FR-067,
/// FR-069): the last characters only, with Pair / Replace / Unpair.
/// A driver never sees any part of the tag.
class _TagBanner extends StatelessWidget {
  const _TagBanner(
    this.car, {
    required this.owner,
    required this.busy,
    required this.onPair,
    required this.onUnpair,
  });

  final Car car;
  final bool owner;
  final bool busy;
  final VoidCallback onPair;
  final VoidCallback onUnpair;

  @override
  Widget build(BuildContext context) {
    final paired = car.hasTag;
    final incomplete = paired && !car.canBeFueled;
    final suffix = owner ? car.tagSuffix : null;
    final text = !paired
        ? 'fuel.cars.detail.no_tag'.tr()
        : incomplete
        ? 'fuel.cars.detail.incomplete'.tr()
        : suffix == null
        ? 'fuel.cars.detail.tag_paired'.tr()
        : 'fuel.cars.tag.paired'.tr(namedArgs: {'suffix': suffix});
    final good = paired && !incomplete;
    return Container(
      key: ValueKey(good ? 'tag-paired' : 'tag-missing'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: good ? FuelColors.primaryLight : FuelColors.warningLight,
        borderRadius: BorderRadius.circular(FuelRadius.iconBox),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              good
                  ? const Icon(Icons.nfc, color: FuelColors.primaryDark)
                  : SvgPicture.asset(
                      FuelAssets.info,
                      width: 22,
                      height: 22,
                      colorFilter: const ColorFilter.mode(
                        FuelColors.warning,
                        BlendMode.srcIn,
                      ),
                    ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(text, key: const ValueKey('tag-banner-text')),
              ),
            ],
          ),
          if (owner)
            Wrap(
              alignment: WrapAlignment.end,
              spacing: 4,
              children: [
                if (!paired)
                  TextButton(
                    key: const ValueKey('tag-pair'),
                    onPressed: busy ? null : onPair,
                    child: Text('fuel.cars.tag.pair'.tr()),
                  )
                else ...[
                  TextButton(
                    key: const ValueKey('tag-replace'),
                    onPressed: busy ? null : onPair,
                    child: Text('fuel.cars.tag.replace'.tr()),
                  ),
                  TextButton(
                    key: const ValueKey('tag-unpair'),
                    onPressed: busy ? null : onUnpair,
                    style: TextButton.styleFrom(
                      foregroundColor: FuelColors.error,
                    ),
                    child: Text('fuel.cars.tag.unpair'.tr()),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
}

class _DriversSection extends StatelessWidget {
  const _DriversSection({
    required this.state,
    required this.onRemove,
    required this.onInvite,
  });

  final CarDetailState state;
  final void Function(DriverEntry) onRemove;
  final VoidCallback onInvite;

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<CarDetailCubit>();
    final empty = state.drivers.isEmpty && state.invitations.isEmpty;
    return Column(
      key: const ValueKey('drivers-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              'fuel.drivers.title'.tr(),
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            TextButton.icon(
              key: const ValueKey('invite-driver'),
              onPressed: onInvite,
              icon: const Icon(Icons.person_add_alt_1),
              label: Text('fuel.drivers.invite'.tr()),
            ),
          ],
        ),
        if (empty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Text(
              'fuel.drivers.none'.tr(),
              key: const ValueKey('drivers-empty'),
              style: const TextStyle(color: FuelColors.textSecondary),
            ),
          ),
        for (final d in state.drivers)
          DriverTile(
            person: d.person,
            categories: d.categories,
            busy: state.removingId == d.person.id,
            onRemove: state.removingId == null ? () => onRemove(d) : null,
          ),
        for (final i in state.invitations)
          DriverTile(
            person: i.counterpart ?? Person(id: i.driverId),
            invitation: i,
            onCancel: () => cubit.cancelInvitation(i.id),
          ),
      ],
    );
  }
}
