import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/routing/app_router.dart';
import '../../../../../core/theme/app_colors.dart';
import '../../../../../core/theme/app_constants.dart';
import '../../../domain/entities/allowance_request.dart';
import '../../bloc/requests_inbox_cubit.dart';
import '../../widgets/allowance_error_text.dart';
import '../../widgets/child_tile.dart';
import '../../widgets/money_text.dart';
import '../../widgets/request_status_chip.dart';

/// Parent: requests from all children (FR-053). Waiting ones first, then
/// answered ones. Tapping a row opens the answer sheet. Needs a
/// [RequestsInboxCubit] above it.
class RequestsInboxPage extends StatelessWidget {
  const RequestsInboxPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text('allowance.inbox.title'.tr())),
      body: BlocBuilder<RequestsInboxCubit, RequestsInboxState>(
        builder: (context, state) {
          final cubit = context.read<RequestsInboxCubit>();
          final empty = state.pending.isEmpty && state.resolved.isEmpty;
          return RefreshIndicator(
            onRefresh: cubit.refresh,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.all(AppConstants.spacingMd),
              children: [
                if (state.errorCode != null) ...[
                  AllowanceErrorText(state.errorCode),
                  const SizedBox(height: AppConstants.spacingSm),
                ],
                if (state.loading && empty)
                  const Padding(
                    padding: EdgeInsets.all(AppConstants.spacingXl),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (empty && state.errorCode == null)
                  Padding(
                    padding: const EdgeInsets.all(AppConstants.spacingXl),
                    child: Center(
                      child: Text(
                        'allowance.inbox.empty'.tr(),
                        style: const TextStyle(color: AppColors.textSecondary),
                      ),
                    ),
                  ),
                if (state.pending.isNotEmpty) ...[
                  _Header('allowance.inbox.waiting'.tr()),
                  for (final r in state.pending) _RequestRow(request: r),
                ],
                if (state.resolved.isNotEmpty) ...[
                  const SizedBox(height: AppConstants.spacingMd),
                  _Header('allowance.inbox.answered'.tr()),
                  for (final r in state.resolved) _RequestRow(request: r),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final String text;

  const _Header(this.text);

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: AppConstants.spacingSm),
    child: Text(
      text,
      style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
    ),
  );
}

class _RequestRow extends StatelessWidget {
  final AllowanceRequest request;

  const _RequestRow({required this.request});

  @override
  Widget build(BuildContext context) {
    final locale = context.locale.toString();
    final pending = request.status == RequestStatus.pending;
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: AppConstants.spacingSm),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => context.push(AppRouterName.walletRequestPath(request.id)),
        child: Padding(
          padding: const EdgeInsets.all(AppConstants.spacingMd),
          child: Row(
            children: [
              ChildAvatar(name: request.childName),
              const SizedBox(width: AppConstants.spacingMd),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      request.childName,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${'allowance.requestReasons.${request.reason.wireName}'.tr()} · '
                      '${DateFormat.MMMd(locale).add_jm().format(request.createdAt.toLocal())}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    if (!pending) ...[
                      const SizedBox(height: 6),
                      RequestStatusChip(
                        request: request,
                        showRequestedAmount: false,
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: AppConstants.spacingSm),
              MoneyText(
                request.amount,
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
