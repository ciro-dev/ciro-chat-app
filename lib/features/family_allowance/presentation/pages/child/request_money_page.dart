import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../core/theme/app_colors.dart';
import '../../../../../core/theme/app_constants.dart';
import '../../../domain/entities/allowance_request.dart';
import '../../../domain/entities/money.dart';
import '../../bloc/request_money_cubit.dart';
import '../../widgets/allowance_error_text.dart';
import '../../widgets/amount_input.dart';
import '../../widgets/money_text.dart';
import '../../widgets/request_status_chip.dart';

/// The child asks for more money (FR-050–052): a preset amount or their own,
/// a reason, and Send. One request at a time: while one is waiting this shows
/// it, with Cancel. It needs a connection and is never queued (FR-073).
/// Needs a [RequestMoneyCubit] above it.
class RequestMoneyPage extends StatelessWidget {
  const RequestMoneyPage({super.key});

  Future<void> _otherAmount(BuildContext context) async {
    final cubit = context.read<RequestMoneyCubit>();
    final max = cubit.state.maxRequest;
    final amount = await showModalBottomSheet<Money>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          20,
          16,
          16 + MediaQuery.of(sheetContext).viewInsets.bottom,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'allowance.request.otherAmount'.tr(),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (max != null) ...[
                const SizedBox(height: 4),
                Text(
                  'allowance.request.maxHint'.tr(
                    namedArgs: {
                      'max': formatMoney(
                        max,
                        context.locale.toString(),
                        currency: 'allowance.currency'.tr(),
                      ),
                    },
                  ),
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
              ],
              const SizedBox(height: AppConstants.spacingMd),
              AmountNumpadInput(
                initial: cubit.state.amount,
                max: max,
                maxErrorKey: 'allowance.request.tooMuch',
                onSubmitted: (amount) => Navigator.of(sheetContext).pop(amount),
              ),
            ],
          ),
        ),
      ),
    );
    if (amount != null) cubit.selectAmount(amount);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text('allowance.request.title'.tr())),
      body: BlocConsumer<RequestMoneyCubit, RequestMoneyState>(
        listenWhen: (a, b) => a.status != b.status,
        listener: (context, state) {
          final key = switch (state.status) {
            RequestMoneyStatus.sent => 'allowance.request.sent',
            RequestMoneyStatus.cancelled => 'allowance.request.cancelledDone',
            _ => null,
          };
          if (key != null) {
            ScaffoldMessenger.of(
              context,
            ).showSnackBar(SnackBar(content: Text(key.tr())));
            context.read<RequestMoneyCubit>().acknowledge();
          }
        },
        builder: (context, state) {
          final pending = state.pending;
          return ListView(
            padding: const EdgeInsets.all(AppConstants.spacingMd),
            children: [
              if (pending != null)
                _PendingView(request: pending, state: state)
              else
                _Form(state: state, onOther: () => _otherAmount(context)),
            ],
          );
        },
      ),
    );
  }
}

class _Form extends StatelessWidget {
  final RequestMoneyState state;
  final VoidCallback onOther;

  const _Form({required this.state, required this.onOther});

  @override
  Widget build(BuildContext context) {
    final cubit = context.read<RequestMoneyCubit>();
    final locale = context.locale.toString();
    final amount = state.amount;
    final presets = [
      for (final riyals in kRequestPresetRiyals)
        if (state.maxRequest == null ||
            Money(riyals * 100) <= state.maxRequest!)
          Money(riyals * 100),
    ];
    final isPreset = amount != null && presets.contains(amount);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'allowance.request.amountLabel'.tr(),
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: AppConstants.spacingSm),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final preset in presets)
              ChoiceChip(
                label: Text(
                  formatMoney(
                    preset,
                    locale,
                    currency: 'allowance.currency'.tr(),
                  ),
                ),
                selected: amount == preset,
                onSelected: state.isBusy
                    ? null
                    : (_) => cubit.selectAmount(preset),
              ),
            ChoiceChip(
              label: Text(
                amount != null && !isPreset
                    ? formatMoney(
                        amount,
                        locale,
                        currency: 'allowance.currency'.tr(),
                      )
                    : 'allowance.request.otherAmount'.tr(),
              ),
              selected: amount != null && !isPreset,
              onSelected: state.isBusy ? null : (_) => onOther(),
            ),
          ],
        ),
        const SizedBox(height: AppConstants.spacingLg),
        Text(
          'allowance.request.reasonLabel'.tr(),
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: AppConstants.spacingSm),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final reason in RequestReason.values)
              ChoiceChip(
                label: Text('allowance.requestReasons.${reason.wireName}'.tr()),
                selected: state.reason == reason,
                onSelected: state.isBusy
                    ? null
                    : (_) => cubit.selectReason(reason),
              ),
          ],
        ),
        const SizedBox(height: AppConstants.spacingLg),
        if (state.errorCode != null) ...[
          AllowanceErrorText(state.errorCode),
          const SizedBox(height: AppConstants.spacingSm),
        ],
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            onPressed: state.canSend ? cubit.send : null,
            child: state.status == RequestMoneyStatus.sending
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text('allowance.request.send'.tr()),
          ),
        ),
        const SizedBox(height: AppConstants.spacingSm),
        Text(
          'allowance.request.onlineNote'.tr(),
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
      ],
    );
  }
}

class _PendingView extends StatelessWidget {
  final AllowanceRequest request;
  final RequestMoneyState state;

  const _PendingView({required this.request, required this.state});

  @override
  Widget build(BuildContext context) {
    final locale = context.locale.toString();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'allowance.request.pendingTitle'.tr(),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 4),
        Text(
          'allowance.request.pendingBody'.tr(),
          style: const TextStyle(color: AppColors.textSecondary),
        ),
        const SizedBox(height: AppConstants.spacingMd),
        RequestStatusChip(request: request),
        const SizedBox(height: AppConstants.spacingSm),
        Text(
          '${'allowance.requestReasons.${request.reason.wireName}'.tr()} · '
          '${'allowance.request.expires'.tr(namedArgs: {'time': DateFormat.MMMd(locale).add_jm().format(request.expiresAt.toLocal())})}',
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
        if (state.errorCode != null) ...[
          const SizedBox(height: AppConstants.spacingSm),
          AllowanceErrorText(state.errorCode),
        ],
        const SizedBox(height: AppConstants.spacingLg),
        SizedBox(
          width: double.infinity,
          child: OutlinedButton(
            onPressed: state.isBusy
                ? null
                : context.read<RequestMoneyCubit>().cancelPending,
            child: state.status == RequestMoneyStatus.cancelling
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text('allowance.request.cancel'.tr()),
          ),
        ),
      ],
    );
  }
}
