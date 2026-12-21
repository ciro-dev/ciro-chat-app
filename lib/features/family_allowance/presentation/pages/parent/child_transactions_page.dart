import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../core/theme/app_colors.dart';
import '../../bloc/child_detail_cubit.dart';
import '../../widgets/activity_list_view.dart';

/// Parent: one child's full activity (FR-080, US7): purchases with declined
/// ones and their reasons, failed payouts, top-ups, pull-backs and request
/// outcomes. Needs a [ChildDetailCubit] above it.
class ParentChildTransactionsPage extends StatelessWidget {
  const ParentChildTransactionsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ChildDetailCubit, ChildDetailState>(
      builder: (context, state) {
        final cubit = context.read<ChildDetailCubit>();
        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(
            title: Text(
              'allowance.activity.titleFor'.tr(namedArgs: {'name': state.name}),
            ),
          ),
          body: ActivityListView(
            items: state.transactions,
            hasMore: state.hasMoreTransactions,
            loadingMore: state.loadingMore,
            isOffline: state.errorCode == 'OFFLINE',
            syncedAt: state.summary?.syncedAt,
            errorCode: state.errorCode,
            onRefresh: cubit.refresh,
            onLoadMore: cubit.loadMoreTransactions,
          ),
        );
      },
    );
  }
}
