import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/theme/app_colors.dart';
import '../../../../../core/theme/app_constants.dart';
import '../../../domain/entities/allowance_request.dart';
import '../../../domain/entities/money.dart';
import '../../bloc/requests_inbox_cubit.dart';
import '../../widgets/allowance_error_text.dart';
import '../../widgets/amount_input.dart';
import '../../widgets/child_tile.dart';
import '../../widgets/money_text.dart';
import '../../widgets/request_status_chip.dart';

/// The answer sheet for one request (FR-053–057): Approve in full, Approve
/// another amount (0 < x < requested), or Decline, with an optional note of up
/// to 140 characters and a warning when the amount is above the per-purchase
/// maximum. If the request was already answered (here, on another phone, or
/// from the notification) it shows that instead. This is also where an Android
/// notification tap lands, so Approve and Decline are one tap away.
/// Needs a [RequestsInboxCubit] above it.
class RequestSheet extends StatefulWidget {
  const RequestSheet({super.key});

  @override
  State<RequestSheet> createState() => _RequestSheetState();
}

class _RequestSheetState extends State<RequestSheet> {
  final TextEditingController _note = TextEditingController();

  @override
  void dispose() {
    _note.dispose();
    super.dispose();
  }

  String _money(Money value) => formatMoney(
    value,
    context.locale.toString(),
    currency: 'allowance.currency'.tr(),
  );

  Future<void> _approveFull(AllowanceRequest r) =>
      context.read<RequestsInboxCubit>().approve(
        r,
        r.amount,
        note: _note.text,
        reason: 'allowance.sheet.confirmApprove'.tr(
          namedArgs: {'amount': _money(r.amount), 'name': r.childName},
        ),
      );

  Future<void> _approveOther(AllowanceRequest r) async {
    final cubit = context.read<RequestsInboxCubit>();
    final upTo = Money(r.amount.halalas - 1);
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
                'allowance.sheet.otherTitle'.tr(),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'allowance.sheet.otherHint'.tr(
                  namedArgs: {'max': _money(upTo)},
                ),
                style: const TextStyle(color: AppColors.textSecondary),
              ),
              const SizedBox(height: AppConstants.spacingMd),
              AmountNumpadInput(
                max: upTo,
                maxErrorKey: 'allowance.sheet.otherTooMuch',
                onSubmitted: (value) => Navigator.of(sheetContext).pop(value),
              ),
            ],
          ),
        ),
      ),
    );
    if (amount == null || !mounted) return;
    await cubit.approve(
      r,
      amount,
      note: _note.text,
      reason: 'allowance.sheet.confirmApprove'.tr(
        namedArgs: {'amount': _money(amount), 'name': r.childName},
      ),
    );
  }

  Future<void> _decline(AllowanceRequest r) =>
      context.read<RequestsInboxCubit>().decline(
        r,
        note: _note.text,
        reason: 'allowance.sheet.confirmDecline'.tr(
          namedArgs: {'name': r.childName},
        ),
      );

  void _onAction(BuildContext context, RequestsInboxState state) {
    final cubit = context.read<RequestsInboxCubit>();
    switch (state.actionStatus) {
      case RequestActionStatus.success:
        final key = state.action == RequestAction.approve
            ? 'allowance.sheet.approvedDone'
            : 'allowance.sheet.declinedDone';
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(key.tr())));
        cubit.acknowledgeAction();
        if (context.canPop()) context.pop();
      case RequestActionStatus.failure:
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(allowanceErrorMessage(state.actionErrorCode))),
        );
        cubit.acknowledgeAction();
      case RequestActionStatus.cancelled:
        // Cancelling the unlock is not an error: nothing was sent.
        cubit.acknowledgeAction();
      case RequestActionStatus.idle:
      case RequestActionStatus.working:
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<RequestsInboxCubit, RequestsInboxState>(
      listenWhen: (a, b) => a.actionStatus != b.actionStatus,
      listener: _onAction,
      builder: (context, state) {
        final request = state.selected;
        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(
            title: Text('allowance.sheet.title'.tr()),
            bottom: state.working
                ? const PreferredSize(
                    preferredSize: Size.fromHeight(2),
                    child: LinearProgressIndicator(minHeight: 2),
                  )
                : null,
          ),
          body: request == null
              ? Center(
                  child: state.errorCode == null
                      ? const CircularProgressIndicator()
                      : Padding(
                          padding: const EdgeInsets.all(AppConstants.spacingMd),
                          child: AllowanceErrorText(
                            state.errorCode,
                            textAlign: TextAlign.center,
                          ),
                        ),
                )
              : _Body(
                  request: request,
                  working: state.working,
                  note: _note,
                  onApproveFull: () => _approveFull(request),
                  onApproveOther: () => _approveOther(request),
                  onDecline: () => _decline(request),
                  alreadyAnswered:
                      state.actionErrorCode == 'REQUEST_ALREADY_RESOLVED' ||
                      request.status != RequestStatus.pending,
                ),
        );
      },
    );
  }
}

class _Body extends StatelessWidget {
  final AllowanceRequest request;
  final bool working;
  final bool alreadyAnswered;
  final TextEditingController note;
  final VoidCallback onApproveFull;
  final VoidCallback onApproveOther;
  final VoidCallback onDecline;

  const _Body({
    required this.request,
    required this.working,
    required this.alreadyAnswered,
    required this.note,
    required this.onApproveFull,
    required this.onApproveOther,
    required this.onDecline,
  });

  @override
  Widget build(BuildContext context) {
    final locale = context.locale.toString();
    final pending = request.status == RequestStatus.pending;
    final canSplit = request.amount.halalas > 1;
    return ListView(
      padding: const EdgeInsets.all(AppConstants.spacingMd),
      children: [
        Row(
          children: [
            ChildAvatar(name: request.childName, radius: 26),
            const SizedBox(width: AppConstants.spacingMd),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'allowance.sheet.asking'.tr(
                      namedArgs: {'name': request.childName},
                    ),
                    style: const TextStyle(color: AppColors.textSecondary),
                  ),
                  MoneyText(
                    request.amount,
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: AppConstants.spacingSm),
        Text(
          '${'allowance.requestReasons.${request.reason.wireName}'.tr()} · '
          '${'allowance.sheet.from.${request.source.wireName}'.tr()} · '
          '${DateFormat.MMMd(locale).add_jm().format(request.createdAt.toLocal())}',
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
        if (request.exceedsPerPurchaseMax && pending) ...[
          const SizedBox(height: AppConstants.spacingMd),
          Container(
            padding: const EdgeInsets.all(AppConstants.spacingSm),
            decoration: BoxDecoration(
              color: AppColors.warning.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.warning_amber_rounded,
                  color: AppColors.warning,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'allowance.sheet.exceedsMax'.tr(
                      namedArgs: {'name': request.childName},
                    ),
                    style: const TextStyle(fontSize: 13),
                  ),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: AppConstants.spacingMd),
        if (!pending || alreadyAnswered) ...[
          RequestStatusChip(request: request),
          const SizedBox(height: AppConstants.spacingSm),
          Text(
            'allowance.sheet.alreadyAnswered'.tr(),
            style: const TextStyle(color: AppColors.textSecondary),
          ),
        ] else ...[
          TextField(
            controller: note,
            enabled: !working,
            maxLength: kRequestNoteMaxLength,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: 'allowance.sheet.note'.tr(),
              border: const OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: AppConstants.spacingSm),
          FilledButton(
            onPressed: working ? null : onApproveFull,
            child: Text(
              'allowance.sheet.approveFull'.tr(
                namedArgs: {
                  'amount': formatMoney(
                    request.amount,
                    locale,
                    currency: 'allowance.currency'.tr(),
                  ),
                },
              ),
            ),
          ),
          const SizedBox(height: AppConstants.spacingSm),
          OutlinedButton(
            onPressed: working || !canSplit ? null : onApproveOther,
            child: Text('allowance.sheet.approveOther'.tr()),
          ),
          const SizedBox(height: AppConstants.spacingSm),
          TextButton(
            onPressed: working ? null : onDecline,
            style: TextButton.styleFrom(foregroundColor: AppColors.error),
            child: Text('allowance.sheet.decline'.tr()),
          ),
        ],
      ],
    );
  }
}
