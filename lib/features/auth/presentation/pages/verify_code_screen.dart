import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:ciro_chat_app/core/helpers/responsive.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_constants.dart';
import '../widgets/auth_error_text.dart';
import '../widgets/code_field.dart';
import '../widgets/primary_button.dart';
import '../bloc/auth_cubit.dart';

class VerifyCodeScreen extends StatefulWidget {
  final String phoneNumber;

  const VerifyCodeScreen({super.key, required this.phoneNumber});

  @override
  State<VerifyCodeScreen> createState() => _VerifyCodeScreenState();
}

class _VerifyCodeScreenState extends State<VerifyCodeScreen> {
  final _pin = TextEditingController();

  @override
  void dispose() {
    _pin.dispose();
    super.dispose();
  }

  void _onVerify() {
    if (_pin.text.length == CodeField.length) {
      context.read<AuthCubit>().submitOtp(widget.phoneNumber, _pin.text);
    } else {
      _say('profile_verify_phone_error'.tr());
    }
  }

  void _say(String text, {Color? color}) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text), backgroundColor: color));

  void _onResend() {
    context.read<AuthCubit>().submitPhoneNumber(widget.phoneNumber);
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AuthCubit, AuthState>(
      listener: (context, state) {
        if (state is AuthError) {
          _pin.clear();
          _say(authErrorText(state.failure), color: AppColors.error);
        } else if (state is Unauthenticated) {
          // A new code is on its way: the old one does not work any more.
          _pin.clear();
          _say('profile_verify_phone_resent'.tr());
        } else if (state is Authenticated) {
          // Success! The updated Auth state automatically triggers GoRouter's
          // refreshListenable, ripping this screen away natively.
        }
      },
      builder: (context, state) {
        final isLoading = state is AuthLoading;

        return Scaffold(
          backgroundColor: AppColors.surface,
          body: SafeArea(
            child: Padding(
              padding: EdgeInsets.all(AppConstants.defaultScreenPadding),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  return SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight,
                      ),
                      child: IntrinsicHeight(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            SizedBox(height: 64.resH), // Spacing from top
                            // Header Title
                            Text(
                              'profile_verify_phone_title'.tr(),
                              textAlign: TextAlign.center,
                              style: AppTypography.headline1.copyWith(
                                fontWeight: FontWeight.w700,
                                color: Colors.black,
                              ),
                            ),

                            SizedBox(height: 12.resH),

                            // Subtitle Text Block
                            RichText(
                              textAlign: TextAlign.center,
                              text: TextSpan(
                                style: AppTypography.body1.copyWith(
                                  color: AppColors.textSecondary,
                                ),
                                children: [
                                  TextSpan(
                                    text: 'profile_verify_phone_subtitle_1'
                                        .tr(),
                                  ),
                                  TextSpan(
                                    text: 'profile_verify_phone_subtitle_2'
                                        .tr(),
                                    style: AppTypography.body1.copyWith(
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                  TextSpan(
                                    text: leftToRight(widget.phoneNumber),
                                    style: AppTypography.headline2.copyWith(
                                      fontSize: AppTypography.body1.fontSize,
                                      color: Colors.black,
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            SizedBox(height: 48.resH),

                            // OTP Entry Field
                            CodeField(
                              controller: _pin,
                              onCompleted: (_) => _onVerify(),
                            ),

                            SizedBox(height: 48.resH),

                            // Resend Row
                            Wrap(
                              alignment: WrapAlignment.center,
                              children: [
                                Text(
                                  'profile_verify_phone_no_code'.tr(),
                                  style: AppTypography.body1.copyWith(
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                                GestureDetector(
                                  onTap: isLoading ? null : _onResend,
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

                            // Primary Button
                            PrimaryButton(
                              isLoading: isLoading,
                              onPressed: _onVerify,
                              text: 'profile_verify_phone_btn'.tr(),
                            ),

                            SizedBox(height: 16.resH),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ),
        );
      },
    );
  }
}
