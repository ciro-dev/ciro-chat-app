import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/routing/app_router.dart';
import '../../../../../core/theme/app_colors.dart';
import '../../../../../core/theme/app_constants.dart';
import '../../../domain/entities/allowance_request.dart';
import '../../../domain/entities/child_summary.dart';
import '../../../domain/entities/money.dart';
import '../../bloc/child_detail_cubit.dart';
import '../../widgets/activity_tile.dart';
import '../../widgets/allowance_error_text.dart';
import '../../widgets/child_tile.dart';
import '../../widgets/last_updated_label.dart';
import '../../widgets/money_action_sheet.dart';
import '../../widgets/money_text.dart';
import '../../widgets/pay_now_banner.dart';
import '../../widgets/request_status_chip.dart';

/// How many activity rows the detail shows before "See all".
const int kDetailRecentActivityCount = 5;

/// Parent: one child. The four figures (balance, spent today, spent this
/// month, available today), the card status, the waiting request (US5), money
/// controls (add money, take back) and card pause / resume (US6), the Pay now
/// banner (US3), recent activity with "See all" (US7), the settings entry and
/// Unlink (US8).
class ChildDetailPage extends StatelessWidget {
  const ChildDetailPage({super.key});

  String _money(BuildContext context, Money value) => formatMoney(
    value,
    context.locale.toString(),
    currency: 'allowance.currency'.tr(),
  );

  /// Shows the outcome of a money / card action once, then clears it.
  void _onAction(BuildContext context, ChildDetailState state) {
    final cubit = context.read<ChildDetailCubit>();
    switch (state.actionStatus) {
      case ChildActionStatus.success:
        final key = switch (state.action) {
          ChildAction.topUp => 'allowance.money.doneTopUp',
          ChildAction.pullBack => 'allowance.money.donePullBack',
          ChildAction.pauseCard => 'allowance.card.donePaused',
          ChildAction.resumeCard => 'allowance.card.doneResumed',
          ChildAction.payNow => 'allowance.payNow.done',
          ChildAction.unlink => null,
          null => null,
        };
        if (key != null)
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(key.tr())));
        if (state.action == ChildAction.unlink) {
          final returned = state.unlinkedReturned;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'allowance.unlink.done'.tr(
                  namedArgs: {
                    'name': state.name,
                    'amount': returned == null ? '' : _money(context, returned),
                  },
                ),
              ),
            ),
          );
          // The child is gone: back to the wallet (US8-2).
          cubit.acknowledgeAction();
          context.go(AppRouterName.wallet);
          return;
        }
      case ChildActionStatus.failure:
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(allowanceErrorMessage(state.actionErrorCode))),
        );
      case ChildActionStatus.cancelled:
        // Cancelling the unlock is not an error: nothing was sent.
        break;
      case ChildActionStatus.idle:
      case ChildActionStatus.working:
        return;
    }
    cubit.acknowledgeAction();
  }

  Future<void> _addMoney(BuildContext context, ChildDetailState state) async {
    final cubit = context.read<ChildDetailCubit>();
    final amount = await showMoneyActionSheet(
      context,
      action: MoneyAction.topUp,
      childName: state.name,
    );
    if (amount == null || !context.mounted) return;
    await cubit.topUp(
      amount,
      reason: 'allowance.money.confirmTopUp'.tr(
        namedArgs: {'amount': _money(context, amount), 'name': state.name},
      ),
    );
  }

  Future<void> _takeBack(BuildContext context, ChildDetailState state) async {
    final cubit = context.read<ChildDetailCubit>();
    final amount = await showMoneyActionSheet(
      context,
      action: MoneyAction.pullBack,
      childName: state.name,
      max: state.summary?.balance,
    );
    if (amount == null || !context.mounted) return;
    await cubit.pullBack(
      amount,
      reason: 'allowance.money.confirmPullBack'.tr(
        namedArgs: {'amount': _money(context, amount), 'name': state.name},
      ),
    );
  }

  Future<void> _toggleCard(
    BuildContext context,
    ChildDetailState state,
    CardStatus status,
  ) async {
    final cubit = context.read<ChildDetailCubit>();
    final pausing = status == CardStatus.active;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          (pausing ? 'allowance.card.pauseTitle' : 'allowance.card.resumeTitle')
              .tr(namedArgs: {'name': state.name}),
        ),
        content: Text(
          (pausing ? 'allowance.card.pauseBody' : 'allowance.card.resumeBody')
              .tr(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text('allowance.cancel'.tr()),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(
              (pausing ? 'allowance.card.pause' : 'allowance.card.resume').tr(),
            ),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final reason =
        (pausing
                ? 'allowance.card.confirmPause'
                : 'allowance.card.confirmResume')
            .tr();
    if (pausing) {
      await cubit.pauseCard(reason: reason);
    } else {
      await cubit.resumeCard(reason: reason);
    }
  }

  Future<void> _unlink(BuildContext context, ChildDetailState state) async {
    final cubit = context.read<ChildDetailCubit>();
    final balance = state.summary?.balance ?? state.item?.balance;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          'allowance.unlink.title'.tr(namedArgs: {'name': state.name}),
        ),
        content: Text(
          'allowance.unlink.body'.tr(
            namedArgs: {
              'name': state.name,
              'balance': balance == null ? '' : _money(context, balance),
            },
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text('allowance.cancel'.tr()),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: AppColors.error),
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text('allowance.unlink.confirmButton'.tr()),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await cubit.unlink(
      reason: 'allowance.unlink.confirmReason'.tr(
        namedArgs: {'name': state.name},
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<ChildDetailCubit, ChildDetailState>(
      listenWhen: (previous, current) =>
          previous.actionStatus != current.actionStatus &&
          current.actionStatus != ChildActionStatus.idle &&
          current.actionStatus != ChildActionStatus.working,
      listener: _onAction,
      builder: (context, state) {
        final summary = state.summary;
        final busy = state.actionRunning;
        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(
            title: Text(state.name),
            actions: [
              IconButton(
                tooltip: 'allowance.detail.settings'.tr(),
                icon: const Icon(Icons.tune),
                onPressed: () => context.push(
                  AppRouterName.walletChildSettingsPath(state.childId),
                ),
              ),
            ],
            bottom: busy
                ? const PreferredSize(
                    preferredSize: Size.fromHeight(2),
                    child: LinearProgressIndicator(minHeight: 2),
                  )
                : null,
          ),
          body: RefreshIndicator(
            onRefresh: context.read<ChildDetailCubit>().refresh,
            child: ListView(
              padding: const EdgeInsets.all(AppConstants.spacingMd),
              children: [
                Row(
                  children: [
                    ChildAvatar(
                      name: state.name,
                      avatarUrl: state.item?.avatarUrl,
                      radius: 30,
                    ),
                    const SizedBox(width: AppConstants.spacingMd),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            state.name,
                            style: const TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          if (summary != null) ...[
                            const SizedBox(height: 4),
                            CardStatusBadge(status: summary.cardStatus),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: AppConstants.spacingLg),
                if (summary?.failedPayout != null) ...[
                  PayNowBanner(
                    payout: summary!.failedPayout!,
                    childName: state.name,
                    busy: busy && state.action == ChildAction.payNow,
                    onPay: () => context.read<ChildDetailCubit>().payNow(
                      reason: 'allowance.payNow.confirm'.tr(
                        namedArgs: {'name': state.name},
                      ),
                    ),
                  ),
                  const SizedBox(height: AppConstants.spacingMd),
                ],
                if (summary == null && state.errorCode == null)
                  const Center(child: CircularProgressIndicator())
                else if (summary != null)
                  Container(
                    padding: const EdgeInsets.all(AppConstants.spacingMd),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: _Figure(
                                label: 'allowance.children.balance'.tr(),
                                child: MoneyText(
                                  summary.balance,
                                  style: _figureStyle,
                                ),
                              ),
                            ),
                            Expanded(
                              child: _Figure(
                                label: 'allowance.children.spentToday'.tr(),
                                child: MoneyText(
                                  summary.spentToday,
                                  style: _figureStyle,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: AppConstants.spacingMd),
                        Row(
                          children: [
                            Expanded(
                              child: _Figure(
                                label: 'allowance.detail.spentThisMonth'.tr(),
                                child: MoneyText(
                                  summary.spentThisMonth,
                                  style: _figureStyle,
                                ),
                              ),
                            ),
                            Expanded(
                              child: _Figure(
                                label: 'allowance.figures.availableToday'.tr(),
                                child: MoneyText(
                                  summary.availableToday,
                                  style: _figureStyle,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                if (summary?.pendingRequest != null) ...[
                  const SizedBox(height: AppConstants.spacingMd),
                  _PendingRequestCard(request: summary!.pendingRequest!),
                ],
                if (state.errorCode != null) ...[
                  const SizedBox(height: AppConstants.spacingSm),
                  if (state.errorCode == 'OFFLINE' && summary?.syncedAt != null)
                    LastUpdatedLabel(syncedAt: summary!.syncedAt)
                  else
                    AllowanceErrorText(state.errorCode),
                ],
                if (summary != null) ...[
                  const SizedBox(height: AppConstants.spacingMd),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: busy
                              ? null
                              : () => _addMoney(context, state),
                          icon: const Icon(Icons.add),
                          label: Text('allowance.money.topUp'.tr()),
                        ),
                      ),
                      const SizedBox(width: AppConstants.spacingSm),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: busy || !summary.balance.isPositive
                              ? null
                              : () => _takeBack(context, state),
                          icon: const Icon(Icons.undo),
                          label: Text('allowance.money.pullBack'.tr()),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: AppConstants.spacingMd),
                  // A Column, not a ListTile with a trailing button: at the largest
                  // accessibility text sizes the button would take the whole tile.
                  Card(
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(AppConstants.spacingMd),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                summary.cardStatus == CardStatus.paused
                                    ? Icons.pause_circle
                                    : Icons.credit_card,
                                color: AppColors.primary,
                              ),
                              const SizedBox(width: AppConstants.spacingMd),
                              Expanded(
                                child: Text(
                                  'allowance.card.title'.tr(),
                                  style: const TextStyle(fontSize: 16),
                                ),
                              ),
                              CardStatusBadge(status: summary.cardStatus),
                            ],
                          ),
                          if (summary.cardStatus != CardStatus.inactive)
                            Align(
                              alignment: AlignmentDirectional.centerEnd,
                              child: TextButton(
                                onPressed: busy
                                    ? null
                                    : () => _toggleCard(
                                        context,
                                        state,
                                        summary.cardStatus,
                                      ),
                                child: Text(
                                  (summary.cardStatus == CardStatus.active
                                          ? 'allowance.card.pause'
                                          : 'allowance.card.resume')
                                      .tr(),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
                if (state.transactions.isNotEmpty) ...[
                  const SizedBox(height: AppConstants.spacingMd),
                  Container(
                    padding: const EdgeInsets.fromLTRB(
                      AppConstants.spacingMd,
                      AppConstants.spacingSm,
                      AppConstants.spacingMd,
                      AppConstants.spacingSm,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'allowance.activity.recent'.tr(),
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () => context.push(
                                AppRouterName.walletChildTransactionsPath(
                                  state.childId,
                                ),
                              ),
                              child: Text('allowance.activity.seeAll'.tr()),
                            ),
                          ],
                        ),
                        for (final item in state.transactions.take(
                          kDetailRecentActivityCount,
                        ))
                          ActivityTile(key: ValueKey(item.id), item: item),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: AppConstants.spacingMd),
                Card(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: ListTile(
                    leading: const Icon(Icons.tune, color: AppColors.primary),
                    title: Text('allowance.settings.title'.tr()),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push(
                      AppRouterName.walletChildSettingsPath(state.childId),
                    ),
                  ),
                ),
                const SizedBox(height: AppConstants.spacingSm),
                TextButton.icon(
                  onPressed: busy ? null : () => _unlink(context, state),
                  style: TextButton.styleFrom(foregroundColor: AppColors.error),
                  icon: const Icon(Icons.link_off),
                  label: Text(
                    'allowance.unlink.action'.tr(
                      namedArgs: {'name': state.name},
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

const _figureStyle = TextStyle(fontSize: 18, fontWeight: FontWeight.bold);

/// A request waiting for this parent's answer, with a way into the sheet (US5).
class _PendingRequestCard extends StatelessWidget {
  final AllowanceRequest request;

  const _PendingRequestCard({required this.request});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(AppConstants.spacingMd),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'allowance.detail.requestWaiting'.tr(),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: AppConstants.spacingSm),
          RequestStatusChip(request: request),
          const SizedBox(height: AppConstants.spacingSm),
          SizedBox(
            width: double.infinity,
            child: FilledButton(
              onPressed: () =>
                  context.push(AppRouterName.walletRequestPath(request.id)),
              child: Text('allowance.detail.answer'.tr()),
            ),
          ),
        ],
      ),
    );
  }
}

class _Figure extends StatelessWidget {
  final String label;
  final Widget child;

  const _Figure({required this.label, required this.child});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
        const SizedBox(height: 4),
        child,
      ],
    );
  }
}
