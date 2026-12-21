import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/routing/app_router.dart';
import '../../../../../core/theme/app_colors.dart';
import '../../../../../core/theme/app_constants.dart';
import '../../../domain/entities/allowance_settings.dart';
import '../../../domain/entities/child_summary.dart';
import '../../bloc/child_allowance_cubit.dart';
import '../../widgets/activity_tile.dart';
import '../../widgets/allowance_error_text.dart';
import '../../widgets/allowance_figures_card.dart';
import '../../widgets/category_chips.dart';
import '../../widgets/child_tile.dart';
import '../../widgets/dev_tools_tap_target.dart';
import '../../widgets/last_updated_label.dart';
import '../../widgets/money_text.dart';
import '../../widgets/request_status_chip.dart';

/// How many activity rows the home shows before "See all".
const int kHomeRecentActivityCount = 5;

/// The child's wallet (FR-076, FR-070): the three figures with the reset time,
/// the card status, the request status, the read-only limits (FR-071) and the
/// recent activity. Everything comes from the cache; offline it shows when it
/// was last updated (FR-074). Needs a [ChildAllowanceCubit] above it.
class ChildAllowanceHomePage extends StatefulWidget {
  const ChildAllowanceHomePage({super.key});

  @override
  State<ChildAllowanceHomePage> createState() => _ChildAllowanceHomePageState();
}

class _ChildAllowanceHomePageState extends State<ChildAllowanceHomePage>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      context.read<ChildAllowanceCubit>().refresh();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        // 026 FR-060: 7 taps open the hidden simulator (dev builds only).
        title: DevToolsTapTarget(child: Text('allowance.child.title'.tr())),
        leading: context.canPop()
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => context.pop(),
              )
            : null,
      ),
      body: BlocBuilder<ChildAllowanceCubit, ChildAllowanceState>(
        builder: (context, state) {
          final settings = state.settings;
          return RefreshIndicator(
            onRefresh: context.read<ChildAllowanceCubit>().refresh,
            child: ListView(
              padding: const EdgeInsets.all(AppConstants.spacingMd),
              children: [
                if (state.parent != null)
                  Text(
                    'allowance.child.linkedTo'.tr(
                      namedArgs: {'name': state.parent!.name},
                    ),
                    style: const TextStyle(color: AppColors.textSecondary),
                  ),
                if (state.isOffline && state.syncedAt != null) ...[
                  const SizedBox(height: AppConstants.spacingXs),
                  LastUpdatedLabel(syncedAt: state.syncedAt),
                ] else if (state.errorCode != null &&
                    settings == null &&
                    state.summary == null) ...[
                  const SizedBox(height: AppConstants.spacingXs),
                  AllowanceErrorText(state.errorCode),
                ],
                const SizedBox(height: AppConstants.spacingMd),
                if (state.summary != null) ...[
                  AllowanceFiguresCard(summary: state.summary!),
                  const SizedBox(height: AppConstants.spacingMd),
                  _CardAndRequest(summary: state.summary!),
                  const SizedBox(height: AppConstants.spacingMd),
                ],
                if (settings == null && state.summary == null && !state.loaded)
                  const Center(child: CircularProgressIndicator())
                else if (settings != null)
                  _LimitsSection(settings: settings),
                if (state.transactions.isNotEmpty) ...[
                  const SizedBox(height: AppConstants.spacingMd),
                  _RecentActivity(items: state.transactions),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

/// Card status, the request status chip and the "ask for more" entry (US5).
class _CardAndRequest extends StatelessWidget {
  final ChildSummary summary;

  const _CardAndRequest({required this.summary});

  @override
  Widget build(BuildContext context) {
    final pending = summary.pendingRequest;
    final answered = summary.lastResolvedRequest;
    return Container(
      padding: const EdgeInsets.all(AppConstants.spacingMd),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.credit_card, color: AppColors.primary),
              const SizedBox(width: AppConstants.spacingSm),
              Expanded(
                child: Text(
                  'allowance.card.title'.tr(),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              CardStatusBadge(status: summary.cardStatus),
            ],
          ),
          if (summary.cardStatus == CardStatus.paused) ...[
            const SizedBox(height: 4),
            Text(
              'allowance.child.cardPausedNote'.tr(),
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: AppConstants.spacingMd),
          if (pending != null) ...[
            RequestStatusChip(request: pending),
            const SizedBox(height: AppConstants.spacingSm),
          ] else if (answered != null) ...[
            RequestStatusChip(request: answered),
            const SizedBox(height: AppConstants.spacingSm),
          ],
          SizedBox(
            width: double.infinity,
            child: pending != null
                ? OutlinedButton.icon(
                    onPressed: () =>
                        context.push(AppRouterName.walletAllowanceRequest),
                    icon: const Icon(Icons.visibility_outlined),
                    label: Text('allowance.child.viewRequest'.tr()),
                  )
                : FilledButton.icon(
                    onPressed: () =>
                        context.push(AppRouterName.walletAllowanceRequest),
                    icon: const Icon(Icons.add),
                    label: Text('allowance.child.askMore'.tr()),
                  ),
          ),
        ],
      ),
    );
  }
}

class _RecentActivity extends StatelessWidget {
  final List items;

  const _RecentActivity({required this.items});

  @override
  Widget build(BuildContext context) {
    final recent = items.take(kHomeRecentActivityCount).toList();
    return Container(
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
                onPressed: () =>
                    context.push(AppRouterName.walletAllowanceTransactions),
                child: Text('allowance.activity.seeAll'.tr()),
              ),
            ],
          ),
          for (final item in recent)
            ActivityTile(key: ValueKey(item.id), item: item),
        ],
      ),
    );
  }
}

class _LimitsSection extends StatelessWidget {
  final AllowanceSettings settings;

  const _LimitsSection({required this.settings});

  @override
  Widget build(BuildContext context) {
    final monthly = settings.monthlyAmount;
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
            'allowance.child.limitsTitle'.tr(),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 2),
          Text(
            'allowance.child.limitsNote'.tr(),
            style: const TextStyle(
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: AppConstants.spacingMd),
          _Row(
            label: 'allowance.settings.dailyLimit'.tr(),
            value: MoneyText(settings.dailyLimit, style: _valueStyle),
          ),
          _Row(
            label: 'allowance.settings.perPurchaseMax'.tr(),
            value: MoneyText(settings.perPurchaseMax, style: _valueStyle),
          ),
          _Row(
            label: 'allowance.settings.monthlyAmount'.tr(),
            value: monthly.isZero
                ? Text('allowance.child.noAllowance'.tr(), style: _valueStyle)
                : MoneyText(monthly, style: _valueStyle),
          ),
          if (monthly.isPositive)
            _Row(
              label: 'allowance.settings.payoutDay'.tr(),
              value: Text(
                'allowance.child.payoutDay'.tr(
                  namedArgs: {'day': '${settings.payoutDay}'},
                ),
                style: _valueStyle,
              ),
            ),
          const SizedBox(height: AppConstants.spacingMd),
          Text(
            'allowance.settings.blockedCategories'.tr(),
            style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: AppConstants.spacingSm),
          CategoryChips(
            blocked: settings.blockedCategories.toSet(),
            alwaysBlocked: settings.alwaysBlockedCategories,
            readOnly: true,
          ),
        ],
      ),
    );
  }
}

const _valueStyle = TextStyle(fontSize: 15, fontWeight: FontWeight.w600);

class _Row extends StatelessWidget {
  final String label;
  final Widget value;

  const _Row({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
          ),
          const SizedBox(width: AppConstants.spacingSm),
          Flexible(
            child: Align(
              alignment: AlignmentDirectional.centerEnd,
              child: value,
            ),
          ),
        ],
      ),
    );
  }
}
