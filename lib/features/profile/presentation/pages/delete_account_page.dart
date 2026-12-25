import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/helpers/responsive.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_constants.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../auth/presentation/widgets/auth_error_text.dart';
import '../../../auth/presentation/widgets/code_field.dart';
import '../../domain/entities/account_deletion_info.dart';
import '../bloc/delete_account_cubit.dart';
import '../bloc/profile_cubit.dart';
import '../widgets/profile_failure_text.dart';

/// Says what is deleted and what stays, then deletes the account with a code
/// that is sent to the user's phone.
class DeleteAccountPage extends StatefulWidget {
  const DeleteAccountPage({super.key});

  @override
  State<DeleteAccountPage> createState() => _DeleteAccountPageState();
}

class _DeleteAccountPageState extends State<DeleteAccountPage> {
  final _code = TextEditingController();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  void _confirm() {
    if (_code.text.length != CodeField.length) {
      showProfileMessage(context, 'profile_verify_phone_error'.tr());
      return;
    }
    context.read<DeleteAccountCubit>().confirm(_code.text);
  }

  void _onFailure(BuildContext context, DeleteAccountState state) {
    // Without [info] the whole page shows the error.
    if (state.info == null) return;
    _code.clear();
    showProfileMessage(context, _errorText(state.failure!));
  }

  /// 400 is a wrong or an old code.
  static String _errorText(Failure failure) =>
      failure is ServerFailure && failure.statusCode == 400
      ? 'profile_verify_phone_invalid'.tr()
      : authErrorText(failure);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        centerTitle: true,
        title: Text(
          'delete_account.title'.tr(),
          style: AppTypography.subtitle1,
        ),
      ),
      body: SafeArea(
        child: BlocConsumer<DeleteAccountCubit, DeleteAccountState>(
          listenWhen: (_, state) => state.failure != null,
          listener: _onFailure,
          builder: (context, state) {
            final info = state.info;
            if (info != null) return _content(context, state, info);
            final failure = state.failure;
            return failure == null
                ? const ProfileLoading()
                : ProfileLoadError(
                    failure: failure,
                    onRetry: context.read<DeleteAccountCubit>().load,
                  );
          },
        ),
      ),
    );
  }

  Widget _content(
    BuildContext context,
    DeleteAccountState state,
    AccountDeletionInfo info,
  ) {
    final cubit = context.read<DeleteAccountCubit>();
    return SingleChildScrollView(
      padding: EdgeInsets.all(AppConstants.defaultScreenPadding),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'delete_account.intro'.tr(),
            style: AppTypography.body1.copyWith(fontWeight: FontWeight.w600),
          ),
          SizedBox(height: 24.resH),
          _Points(
            title: 'delete_account.goes'.tr(),
            icon: Icons.delete_outline,
            color: AppColors.error,
            points: [
              'delete_account.goes_profile'.tr(),
              'delete_account.goes_posts'.tr(),
              'delete_account.goes_groups'.tr(),
              if (info.translationMinutes > 0)
                'delete_account.goes_minutes'.tr(
                  namedArgs: {'minutes': '${info.translationMinutes}'},
                ),
            ],
          ),
          SizedBox(height: 24.resH),
          _Points(
            title: 'delete_account.stays'.tr(),
            icon: Icons.info_outline,
            color: AppColors.textSecondary,
            points: [
              'delete_account.stays_messages'.tr(),
              'delete_account.stays_payments'.tr(),
            ],
          ),
          SizedBox(height: 32.resH),
          if (info.blockers.isNotEmpty) ...[
            _Points(
              title: 'delete_account.blocked'.tr(),
              icon: Icons.error_outline,
              color: AppColors.warning,
              points: [
                for (final blocker in info.blockers)
                  'delete_account.blocked_${blocker.name}'.tr(),
              ],
            ),
            SizedBox(height: 24.resH),
            _RedButton(
              text: 'profile_retry'.tr(),
              busy: state.busy,
              onPressed: cubit.load,
            ),
          ] else if (!state.codeSent) ...[
            _note(
              'delete_account.send_note'.tr(
                namedArgs: {'phone': _phoneNumber(context)},
              ),
            ),
            SizedBox(height: 16.resH),
            _RedButton(
              text: 'profile_change_phone_btn'.tr(),
              busy: state.busy,
              onPressed: cubit.sendCode,
            ),
          ] else ...[
            _note(
              'delete_account.code_note'.tr(
                namedArgs: {'phone': _phoneNumber(context)},
              ),
            ),
            SizedBox(height: 16.resH),
            Center(child: CodeField(controller: _code)),
            TextButton(
              onPressed: state.busy ? null : cubit.sendCode,
              child: Text(
                'profile_verify_phone_resend'.tr(),
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            ),
            SizedBox(height: 8.resH),
            _RedButton(
              text: 'delete_account.confirm'.tr(),
              busy: state.busy,
              onPressed: _confirm,
            ),
          ],
        ],
      ),
    );
  }

  Widget _note(String text) =>
      Text(text, textAlign: TextAlign.center, style: AppTypography.body2);

  static String _phoneNumber(BuildContext context) {
    final number = context.read<ProfileCubit>().state.profile?.phoneNumber;
    return number == null || number.isEmpty
        ? 'delete_account.your_number'.tr()
        : leftToRight(number);
  }
}

/// A title with a list below it.
class _Points extends StatelessWidget {
  const _Points({
    required this.title,
    required this.icon,
    required this.color,
    required this.points,
  });

  final String title;
  final IconData icon;
  final Color color;
  final List<String> points;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: AppTypography.subtitle1.copyWith(fontSize: 16)),
      for (final point in points)
        Padding(
          padding: EdgeInsets.only(top: 12.resH),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 20, color: color),
              SizedBox(width: 12.resW),
              Expanded(child: Text(point, style: AppTypography.body2)),
            ],
          ),
        ),
    ],
  );
}

class _RedButton extends StatelessWidget {
  const _RedButton({
    required this.text,
    required this.busy,
    required this.onPressed,
  });

  final String text;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => ElevatedButton(
    onPressed: busy ? null : onPressed,
    style: ElevatedButton.styleFrom(
      backgroundColor: AppColors.error,
      foregroundColor: Colors.white,
      disabledBackgroundColor: AppColors.error.withAlpha(150),
      minimumSize: const Size.fromHeight(52),
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
    ),
    child: busy
        ? const SizedBox.square(
            dimension: 24,
            child: CircularProgressIndicator(
              color: Colors.white,
              strokeWidth: 2.5,
            ),
          )
        : Text(text, textAlign: TextAlign.center),
  );
}
