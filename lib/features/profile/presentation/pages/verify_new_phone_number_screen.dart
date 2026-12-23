import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:pinput/pinput.dart';
import 'package:easy_localization/easy_localization.dart';
import '../../../../core/helpers/responsive.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_constants.dart';
import '../../../auth/presentation/widgets/primary_button.dart';
import '../bloc/change_phone_cubit.dart';
import '../widgets/change_phone_error_text.dart';
import '../widgets/profile_failure_text.dart';

/// Checks the code sent to [phoneNumber]. Pops with `true` once the account
/// has the new number.
class VerifyNewPhoneNumberScreen extends StatefulWidget {
  final String phoneNumber;

  const VerifyNewPhoneNumberScreen({super.key, required this.phoneNumber});

  @override
  State<VerifyNewPhoneNumberScreen> createState() =>
      _VerifyNewPhoneNumberScreenState();
}

class _VerifyNewPhoneNumberScreenState
    extends State<VerifyNewPhoneNumberScreen> {
  final _pinController = TextEditingController();

  @override
  void dispose() {
    _pinController.dispose();
    super.dispose();
  }

  void _onVerify() {
    if (_pinController.text.length != 6) {
      showProfileMessage(context, 'profile_verify_phone_error'.tr());
      return;
    }
    context.read<ChangePhoneCubit>().verify(
      widget.phoneNumber,
      _pinController.text,
    );
  }

  void _onResend() =>
      context.read<ChangePhoneCubit>().sendCode(widget.phoneNumber);

  void _onStateChanged(BuildContext context, ChangePhoneState state) {
    switch (state.status) {
      case ChangePhoneStatus.idle:
      case ChangePhoneStatus.sending:
      case ChangePhoneStatus.verifying:
        break;
      case ChangePhoneStatus.codeSent:
        _pinController.clear();
        showProfileMessage(context, 'profile_verify_phone_resent'.tr());
      case ChangePhoneStatus.changed:
        showProfileMessage(context, 'profile_verify_phone_success'.tr());
        context.pop(true);
      case ChangePhoneStatus.failed:
        final error = state.error ?? ChangePhoneError.unknown;
        showProfileMessage(context, changePhoneErrorText(error));
        if (error == ChangePhoneError.invalidCode) _pinController.clear();
        // The code is used up, and this number will not work with a new one.
        if (error == ChangePhoneError.numberInUse) context.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final defaultPinTheme = PinTheme(
      width: 50.resW, // Fit 6 digits
      height: 56.resH,
      textStyle: AppTypography.headline2,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: AppColors.primary, width: 1.5),
        borderRadius: BorderRadius.circular(AppConstants.defaultBorderRadius),
      ),
    );

    final focusedPinTheme = defaultPinTheme.copyDecorationWith(
      border: Border.all(color: AppColors.primary, width: 2.0),
    );

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        title: Text(
          'profile_verify_phone_title'.tr(),
          style: AppTypography.subtitle1.copyWith(
            fontWeight: FontWeight.w600,
            color: Colors.black,
            fontSize: 18,
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Colors.black),
          onPressed: () => context.pop(),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: EdgeInsets.all(AppConstants.defaultScreenPadding),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(height: 32.resH),

              RichText(
                textAlign: TextAlign.center,
                text: TextSpan(
                  style: AppTypography.body1.copyWith(
                    color: AppColors.textSecondary,
                    fontSize: 16,
                  ),
                  children: [
                    TextSpan(text: 'profile_verify_phone_subtitle_1'.tr()),
                    TextSpan(
                      text: 'profile_verify_phone_subtitle_2'.tr(),
                      style: AppTypography.body1.copyWith(
                        color: AppColors.textPrimary,
                        fontSize: 16,
                      ),
                    ),
                    TextSpan(
                      text: widget.phoneNumber,
                      style: AppTypography.body1.copyWith(
                        color: Colors.black,
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                  ],
                ),
              ),

              SizedBox(height: 48.resH),

              Pinput(
                length: 6, // Updated to 6 slots
                controller: _pinController,
                defaultPinTheme: defaultPinTheme,
                focusedPinTheme: focusedPinTheme,
                submittedPinTheme: defaultPinTheme,
                onCompleted: (_) => _onVerify(),
                cursor: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Container(
                      margin: EdgeInsets.only(bottom: 16.resH),
                      width: 22.resW,
                      height: 2.resH,
                      color: AppColors.primary,
                    ),
                  ],
                ),
              ),

              SizedBox(height: 48.resH),

              Wrap(
                alignment: WrapAlignment.center,
                children: [
                  Text(
                    'profile_verify_phone_no_code'.tr(),
                    style: AppTypography.body1.copyWith(
                      color: AppColors.primary, // Based on image it's green
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  GestureDetector(
                    onTap: _onResend,
                    child: Text(
                      'profile_verify_phone_resend'.tr(),
                      style: AppTypography.body1.copyWith(
                        color: Colors.black,
                        fontWeight: FontWeight.w600,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ],
              ),

              const Spacer(),

              BlocConsumer<ChangePhoneCubit, ChangePhoneState>(
                listener: _onStateChanged,
                builder: (_, state) => PrimaryButton(
                  onPressed: _onVerify,
                  isLoading: state.busy,
                  text: 'profile_verify_phone_btn'.tr(),
                ),
              ),

              SizedBox(height: 16.resH),
            ],
          ),
        ),
      ),
    );
  }
}
