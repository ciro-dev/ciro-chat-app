import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../domain/entities/family_role.dart';
import '../bloc/children_list_cubit.dart';
import 'child_tile.dart';
import 'last_updated_label.dart';

/// "My children" block on the wallet home. Needs a [ChildrenListCubit]
/// above it. For role `none` it also offers "Link to a parent".
class ChildrenSection extends StatelessWidget {
  const ChildrenSection({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ChildrenListCubit, ChildrenListState>(
      builder: (context, state) {
        final children = state.children;
        return Material(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 8, 4),
                // Wrap, not Row: at large text sizes the buttons drop below the title
                // instead of overflowing; at normal size it reads the same as before.
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'allowance.children.title'.tr(),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (children.any((c) => c.hasPendingRequest))
                          IconButton(
                            tooltip: 'allowance.children.requests'.tr(),
                            onPressed: () =>
                                context.push(AppRouterName.walletRequests),
                            icon: Badge(
                              label: Text(
                                '${children.where((c) => c.hasPendingRequest).length}',
                              ),
                              backgroundColor: AppColors.warning,
                              child: const Icon(Icons.inbox_outlined),
                            ),
                          ),
                        if (children.length < 10)
                          TextButton.icon(
                            onPressed: () =>
                                context.push(AppRouterName.walletChildrenAdd),
                            icon: const Icon(Icons.person_add_alt_1, size: 18),
                            label: Text('allowance.children.add'.tr()),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (state.errorCode == 'OFFLINE' && state.syncedAt != null)
                Padding(
                  padding: const EdgeInsetsDirectional.only(
                    start: 16,
                    bottom: 4,
                  ),
                  child: LastUpdatedLabel(syncedAt: state.syncedAt),
                ),
              if (children.isEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
                  child: Text(
                    'allowance.children.empty'.tr(),
                    style: const TextStyle(color: AppColors.textSecondary),
                  ),
                )
              else
                for (final child in children)
                  ChildTile(
                    child: child,
                    onTap: () => context.push(
                      AppRouterName.walletChildPath(child.childId),
                    ),
                  ),
              if (state.role == FamilyRole.none) ...[
                const Divider(height: 1, color: Color(0xFFF0F0F0)),
                ListTile(
                  leading: const Icon(
                    Icons.qr_code_scanner,
                    color: AppColors.primary,
                  ),
                  title: Text('allowance.children.linkToParent'.tr()),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => context.push(AppRouterName.walletAllowanceLink),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
