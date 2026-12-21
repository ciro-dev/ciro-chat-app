import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/routing/app_router.dart';
import '../../../../../core/theme/app_colors.dart';
import '../../../../../core/theme/app_constants.dart';
import '../../bloc/link_to_parent_cubit.dart';
import '../../widgets/allowance_error_text.dart';
import '../../widgets/child_tile.dart';

/// Child: confirm the parent shown by the preview, then wait for the parent
/// to confirm too (FR-002/003). Reads the [LinkToParentCubit] above it.
class LinkConfirmPage extends StatelessWidget {
  const LinkConfirmPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<LinkToParentCubit, LinkToParentState>(
      builder: (context, state) {
        final cubit = context.read<LinkToParentCubit>();
        final preview = state.preview;
        final name = preview?.parentName ?? '';
        return SingleChildScrollView(
          padding: const EdgeInsets.all(AppConstants.spacingLg),
          child: Column(
            children: [
              const SizedBox(height: AppConstants.spacingLg),
              switch (state.status) {
                LinkToParentStatus.previewing => const Padding(
                  padding: EdgeInsets.only(top: 60),
                  child: CircularProgressIndicator(),
                ),
                LinkToParentStatus.preview ||
                LinkToParentStatus.claiming => Column(
                  children: [
                    ChildAvatar(
                      name: name,
                      avatarUrl: preview?.parentAvatarUrl,
                      radius: 36,
                    ),
                    const SizedBox(height: AppConstants.spacingMd),
                    Text(
                      'allowance.link.confirmTitle'.tr(
                        namedArgs: {'name': name},
                      ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: AppConstants.spacingSm),
                    Text(
                      'allowance.link.confirmBody'.tr(
                        namedArgs: {'name': name},
                      ),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.textSecondary),
                    ),
                    const SizedBox(height: AppConstants.spacingLg),
                    ElevatedButton(
                      style: AppConstants.primaryButtonStyle,
                      onPressed: state.status == LinkToParentStatus.claiming
                          ? null
                          : cubit.confirm,
                      child: state.status == LinkToParentStatus.claiming
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text('allowance.link.confirm'.tr()),
                    ),
                    const SizedBox(height: AppConstants.spacingSm),
                    TextButton(
                      onPressed: cubit.scanAgain,
                      child: Text('allowance.cancel'.tr()),
                    ),
                  ],
                ),
                LinkToParentStatus.waiting => Column(
                  children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: AppConstants.spacingLg),
                    Text(
                      'allowance.link.waiting'.tr(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(fontSize: 16),
                    ),
                  ],
                ),
                LinkToParentStatus.linked => Column(
                  children: [
                    const Icon(
                      Icons.check_circle,
                      color: AppColors.success,
                      size: 72,
                    ),
                    const SizedBox(height: AppConstants.spacingMd),
                    Text(
                      'allowance.link.linked'.tr(),
                      style: const TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: AppConstants.spacingLg),
                    ElevatedButton(
                      style: AppConstants.primaryButtonStyle,
                      onPressed: () => context.go(AppRouterName.wallet),
                      child: Text('allowance.done'.tr()),
                    ),
                  ],
                ),
                LinkToParentStatus.failure ||
                LinkToParentStatus.invalidQr => Column(
                  children: [
                    const Icon(
                      Icons.error_outline,
                      color: AppColors.error,
                      size: 64,
                    ),
                    const SizedBox(height: AppConstants.spacingMd),
                    state.status == LinkToParentStatus.invalidQr
                        ? Text(
                            'allowance.link.invalidQr'.tr(),
                            textAlign: TextAlign.center,
                          )
                        : AllowanceErrorText(
                            state.errorCode,
                            textAlign: TextAlign.center,
                          ),
                    const SizedBox(height: AppConstants.spacingLg),
                    ElevatedButton(
                      style: AppConstants.primaryButtonStyle,
                      onPressed: cubit.scanAgain,
                      child: Text('allowance.link.scanAgain'.tr()),
                    ),
                  ],
                ),
                LinkToParentStatus.scanning => const SizedBox.shrink(),
              },
            ],
          ),
        );
      },
    );
  }
}
