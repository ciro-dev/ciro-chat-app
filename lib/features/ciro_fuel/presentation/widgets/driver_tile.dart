import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../domain/entities/driver_invitation.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/person.dart';
import 'fuel_labels.dart';
import 'fuel_style.dart';
import 'person_avatar.dart';

String _personName(Person person) => (person.name?.trim().isNotEmpty ?? false)
    ? person.name!
    : 'fuel.drivers.unknown'.tr();

/// A soft green chip with an ownership category (R-11, D-6).
class CategoryChip extends StatelessWidget {
  const CategoryChip(this.label, {super.key});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      decoration: BoxDecoration(
        color: FuelColors.primaryLight,
        borderRadius: BorderRadius.circular(FuelRadius.pill),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: FuelColors.primaryDark,
        ),
      ),
    );
  }
}

/// A driver of the car, or an invitation that is still open or was declined.
/// The categories of the cars the driver drives show under the name (D-6).
class DriverTile extends StatelessWidget {
  const DriverTile({
    super.key,
    required this.person,
    this.categories = const [],
    this.invitation,
    this.busy = false,
    this.onRemove,
    this.onCancel,
  });

  final Person person;
  final List<OwnershipCategory> categories;

  /// Set for an invitation row; `null` for a driver.
  final DriverInvitation? invitation;
  final bool busy;
  final VoidCallback? onRemove;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final inv = invitation;
    final subtitle = inv != null
        ? switch (inv.status) {
            InvitationStatus.expired => 'fuel.drivers.expired'.tr(),
            _ when inv.isPending => 'fuel.drivers.pending'.tr(),
            _ => 'fuel.drivers.rejected'.tr(),
          }
        : categories.isEmpty
        ? null
        : 'fuel.drivers.drives'.tr(
            namedArgs: {
              'categories': categories.map(ownershipLabel).join(', '),
            },
          );
    final action = inv == null ? onRemove : (inv.isPending ? onCancel : null);
    return Container(
      key: ValueKey('driver-${inv?.id ?? person.id}'),
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: fuelCardDecoration(radius: FuelRadius.tile, shadow: false),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              PersonAvatar(name: person.name, url: person.avatarUrl, size: 52),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _personName(person),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (subtitle != null)
                      Text(
                        subtitle,
                        key: ValueKey('driver-status-${inv?.id ?? person.id}'),
                        style: TextStyle(
                          color: inv != null && !inv.isPending
                              ? FuelColors.error
                              : FuelColors.textSecondary,
                          fontSize: 13,
                        ),
                      ),
                  ],
                ),
              ),
              if (busy)
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          if (!busy && action != null)
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                key: ValueKey('driver-action-${inv?.id ?? person.id}'),
                style: TextButton.styleFrom(
                  foregroundColor: inv == null ? FuelColors.error : null,
                  minimumSize: const Size(48, 44),
                ),
                onPressed: action,
                child: Text(
                  inv == null
                      ? 'fuel.drivers.remove'.tr()
                      : 'fuel.drivers.cancel_invite'.tr(),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// A driver in the owner home's horizontal row (real UI): the photo, the
/// name and one chip per ownership category of the cars they drive (R-11).
class DriverCard extends StatelessWidget {
  const DriverCard({
    super.key,
    required this.person,
    this.categories = const [],
    this.width = 136,
  });

  final Person person;
  final List<OwnershipCategory> categories;
  final double width;

  @override
  Widget build(BuildContext context) {
    return Container(
      key: ValueKey('home-driver-${person.id}'),
      width: width,
      padding: const EdgeInsets.fromLTRB(10, 16, 10, 14),
      decoration: fuelCardDecoration(radius: FuelRadius.tile, shadow: false),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          PersonAvatar(name: person.name, url: person.avatarUrl, size: 72),
          const SizedBox(height: 10),
          Text(
            _personName(person),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
          if (categories.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final c in categories) CategoryChip(ownershipLabel(c)),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
