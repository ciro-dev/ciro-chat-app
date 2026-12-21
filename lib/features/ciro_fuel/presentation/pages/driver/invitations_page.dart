import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../domain/entities/driver_invitation.dart';
import '../../../domain/entities/fuel_enums.dart';
import '../../bloc/invitations_cubit.dart';
import '../../widgets/car_photo.dart';
import '../../widgets/fuel_error_text.dart';
import '../../widgets/fuel_page_text.dart';
import '../../widgets/fuel_style.dart';
import '../../widgets/person_avatar.dart';

/// Invitations to drive someone's car: who invited you, which car, and
/// **Accept** / **Reject** (FR-072).
class InvitationsPage extends StatelessWidget {
  const InvitationsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<InvitationsCubit, InvitationsState>(
      builder: (context, state) {
        final cubit = context.read<InvitationsCubit>();
        final pending = state.pending;
        final answered = state.answered;
        return Scaffold(
          backgroundColor: FuelColors.background,
          appBar: FuelAppBar(title: Text('fuel.invitations.title'.tr())),
          body: FuelPageText(
            child: RefreshIndicator(
              onRefresh: cubit.refresh,
              child: !state.loaded
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: FuelSizes.page,
                      children: [
                        if (state.error != null) ...[
                          FuelErrorText(state.error!),
                          const SizedBox(height: 8),
                        ],
                        if (state.refreshError != null &&
                            state.received.isEmpty)
                          FuelErrorText(state.refreshError!),
                        if (state.received.isEmpty &&
                            state.refreshError == null)
                          Padding(
                            padding: const EdgeInsets.all(24),
                            child: Text(
                              'fuel.invitations.empty'.tr(),
                              key: const ValueKey('invitations-empty'),
                              textAlign: TextAlign.center,
                              style: const TextStyle(
                                color: FuelColors.textSecondary,
                              ),
                            ),
                          ),
                        for (final i in pending)
                          _InvitationCard(
                            i,
                            busy: state.busyId == i.id,
                            locked: state.busyId != null,
                            onAccept: () => cubit.accept(i.id),
                            onReject: () => cubit.reject(i.id),
                          ),
                        if (answered.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Text(
                            'fuel.invitations.earlier'.tr(),
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 8),
                          for (final i in answered)
                            _InvitationCard(
                              i,
                              busy: false,
                              locked: true,
                              onAccept: () {},
                              onReject: () {},
                            ),
                        ],
                      ],
                    ),
            ),
          ),
        );
      },
    );
  }
}

class _InvitationCard extends StatelessWidget {
  const _InvitationCard(
    this.invitation, {
    required this.busy,
    required this.locked,
    required this.onAccept,
    required this.onReject,
  });

  final DriverInvitation invitation;
  final bool busy;
  final bool locked;
  final VoidCallback onAccept;
  final VoidCallback onReject;

  @override
  Widget build(BuildContext context) {
    final car = invitation.car;
    final owner = invitation.counterpart;
    final ownerName = owner?.name ?? 'fuel.drivers.unknown'.tr();
    return Container(
      key: ValueKey('invitation-${invitation.id}'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: FuelColors.surface,
        borderRadius: BorderRadius.circular(FuelRadius.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              PersonAvatar(name: owner?.name, url: owner?.avatarUrl),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  'fuel.invitations.from'.tr(namedArgs: {'name': ownerName}),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          if (car != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                CarPhoto(url: car.imageUrl, size: 56),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${car.brand} ${car.model}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        car.licensePlate,
                        style: const TextStyle(color: FuelColors.textSecondary),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 12),
          if (invitation.isPending)
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    key: ValueKey('reject-${invitation.id}'),
                    onPressed: locked ? null : onReject,
                    child: Text('fuel.invitations.reject'.tr()),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton(
                    key: ValueKey('accept-${invitation.id}'),
                    onPressed: locked ? null : onAccept,
                    child: busy
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text('fuel.invitations.accept'.tr()),
                  ),
                ),
              ],
            )
          else
            Text(
              switch (invitation.status) {
                InvitationStatus.accepted => 'fuel.invitations.accepted'.tr(),
                InvitationStatus.expired => 'fuel.invitations.expired'.tr(),
                _ => 'fuel.invitations.rejected'.tr(),
              },
              key: ValueKey('status-${invitation.id}'),
              style: const TextStyle(color: FuelColors.textSecondary),
            ),
        ],
      ),
    );
  }
}
