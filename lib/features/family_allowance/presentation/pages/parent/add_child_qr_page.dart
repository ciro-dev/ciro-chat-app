import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/routing/app_router.dart';
import '../../../../../core/theme/app_colors.dart';
import '../../../../../core/theme/app_constants.dart';
import '../../bloc/link_child_cubit.dart';
import '../../widgets/allowance_error_text.dart';
import '../../widgets/child_tile.dart';
import '../../widgets/qr_countdown.dart';

/// Parent: show a one-time QR code, then confirm the child who scanned it
/// (FR-001..003). Needs a [LinkChildCubit] above it.
class AddChildQrPage extends StatefulWidget {
  const AddChildQrPage({super.key});

  @override
  State<AddChildQrPage> createState() => _AddChildQrPageState();
}

class _AddChildQrPageState extends State<AddChildQrPage>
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
      context.read<LinkChildCubit>().onResumed();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(title: Text('allowance.addChild.title'.tr())),
      body: SafeArea(
        child: BlocBuilder<LinkChildCubit, LinkChildState>(
          builder: (context, state) {
            return SingleChildScrollView(
              padding: const EdgeInsets.all(AppConstants.spacingLg),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: _body(context, state),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _body(BuildContext context, LinkChildState state) {
    final cubit = context.read<LinkChildCubit>();
    switch (state.status) {
      case LinkChildStatus.creating:
        return const Padding(
          padding: EdgeInsets.only(top: 80),
          child: Center(child: CircularProgressIndicator()),
        );
      case LinkChildStatus.showingCode:
        return Column(
          children: [
            Text(
              'allowance.addChild.instructions'.tr(),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 15,
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: AppConstants.spacingLg),
            QrCountdown(
              payload: state.code!.qrPayload,
              remaining: state.remaining,
            ),
          ],
        );
      case LinkChildStatus.claimed:
      case LinkChildStatus.confirming:
        return _ConfirmStep(
          state: state,
          onConfirm: cubit.confirm,
          onCancel: () => context.pop(),
        );
      case LinkChildStatus.linked:
        final child = state.linkedChild!;
        return Column(
          children: [
            const Icon(Icons.check_circle, color: AppColors.success, size: 72),
            const SizedBox(height: AppConstants.spacingMd),
            Text(
              'allowance.addChild.linked'.tr(namedArgs: {'name': child.name}),
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: AppConstants.spacingLg),
            ElevatedButton(
              style: AppConstants.primaryButtonStyle,
              onPressed: () => context.pushReplacement(
                AppRouterName.walletChildSettingsPath(child.childId),
              ),
              child: Text('allowance.addChild.openSettings'.tr()),
            ),
            const SizedBox(height: AppConstants.spacingSm),
            TextButton(
              onPressed: () => context.pop(),
              child: Text('allowance.done'.tr()),
            ),
          ],
        );
      case LinkChildStatus.expired:
        return _Retry(
          message: 'allowance.addChild.expired'.tr(),
          onRetry: cubit.newCode,
        );
      case LinkChildStatus.failure:
        if (state.child != null && state.errorCode == 'OFFLINE') {
          return _ConfirmStep(
            state: state,
            onConfirm: cubit.confirm,
            onCancel: () => context.pop(),
          );
        }
        return _Retry(
          message: allowanceErrorMessage(state.errorCode),
          onRetry: cubit.newCode,
        );
    }
  }
}

class _ConfirmStep extends StatelessWidget {
  final LinkChildState state;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;

  const _ConfirmStep({
    required this.state,
    required this.onConfirm,
    required this.onCancel,
  });

  @override
  Widget build(BuildContext context) {
    final child = state.child!;
    final busy = state.status == LinkChildStatus.confirming;
    return Column(
      children: [
        Text(
          'allowance.addChild.confirmTitle'.tr(),
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
        ),
        const SizedBox(height: AppConstants.spacingSm),
        Text(
          'allowance.addChild.confirmBody'.tr(),
          textAlign: TextAlign.center,
          style: const TextStyle(color: AppColors.textSecondary),
        ),
        const SizedBox(height: AppConstants.spacingLg),
        ChildAvatar(name: child.name, avatarUrl: child.avatarUrl, radius: 36),
        const SizedBox(height: AppConstants.spacingSm),
        Text(
          child.name,
          style: const TextStyle(fontSize: 20, fontWeight: FontWeight.bold),
        ),
        if (child.phone != null)
          Directionality(
            textDirection: TextDirection.ltr,
            child: Text(
              child.phone!,
              style: const TextStyle(color: AppColors.textSecondary),
            ),
          ),
        const SizedBox(height: AppConstants.spacingMd),
        Text(
          'allowance.addChild.expiresIn'.tr(
            namedArgs: {'time': formatCountdown(state.remaining)},
          ),
          style: const TextStyle(fontSize: 12, color: AppColors.textSecondary),
        ),
        if (state.errorCode != null) ...[
          const SizedBox(height: AppConstants.spacingSm),
          AllowanceErrorText(state.errorCode, textAlign: TextAlign.center),
        ],
        const SizedBox(height: AppConstants.spacingLg),
        ElevatedButton(
          style: AppConstants.primaryButtonStyle,
          onPressed: busy ? null : onConfirm,
          child: busy
              ? const SizedBox(
                  width: 22,
                  height: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text('allowance.addChild.confirm'.tr()),
        ),
        const SizedBox(height: AppConstants.spacingSm),
        TextButton(
          onPressed: busy ? null : onCancel,
          child: Text('allowance.cancel'.tr()),
        ),
      ],
    );
  }
}

class _Retry extends StatelessWidget {
  final String message;
  final VoidCallback onRetry;

  const _Retry({required this.message, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        const SizedBox(height: 60),
        const Icon(
          Icons.timer_off_outlined,
          size: 64,
          color: AppColors.textSecondary,
        ),
        const SizedBox(height: AppConstants.spacingMd),
        Text(
          message,
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 16),
        ),
        const SizedBox(height: AppConstants.spacingLg),
        ElevatedButton(
          style: AppConstants.primaryButtonStyle,
          onPressed: onRetry,
          child: Text('allowance.addChild.newCode'.tr()),
        ),
      ],
    );
  }
}
