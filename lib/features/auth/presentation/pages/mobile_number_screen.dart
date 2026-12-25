import 'package:ciro_chat_app/core/routing/app_router.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:ciro_chat_app/core/helpers/responsive.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../../profile/presentation/pages/legal_page.dart';
import '../widgets/auth_error_text.dart';
import '../widgets/primary_button.dart';
import '../widgets/phone_field_widget.dart';
import '../bloc/auth_cubit.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/theme/app_constants.dart';
import '../../../../core/theme/app_logo.dart';

class MobileNumberScreen extends StatefulWidget {
  const MobileNumberScreen({super.key});

  @override
  State<MobileNumberScreen> createState() => _MobileNumberScreenState();
}

class _MobileNumberScreenState extends State<MobileNumberScreen> {
  String _phoneNumber = '';
  bool _isValid = false;
  final _formKey = GlobalKey<FormState>();

  void _onSendCode() {
    if (_isValid && _phoneNumber.isNotEmpty) {
      context.read<AuthCubit>().submitPhoneNumber(_phoneNumber);
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<AuthCubit, AuthState>(
      // The code screen opens on top of this one and says the rest itself.
      listenWhen: (_, _) => ModalRoute.of(context)?.isCurrent ?? true,
      listener: (context, state) {
        if (state is AuthError) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(authErrorText(state.failure)),
              backgroundColor: AppColors.error,
            ),
          );
        } else if (state is Unauthenticated && _phoneNumber.isNotEmpty) {
          // Send OTP was successful natively.
          context.push(
            '${AppRouterName.auth}/${AppRouterName.verify}',
            extra: _phoneNumber,
          );
        }
      },
      builder: (context, state) {
        final isLoading = state is AuthLoading;

        return Scaffold(
          backgroundColor: AppColors.surface, // Reverted to static color
          body: SafeArea(
            child: Padding(
              padding: EdgeInsets.all(AppConstants.defaultScreenPadding),
              child: Form(
                key: _formKey,
                child: CustomScrollView(
                  slivers: [
                    SliverToBoxAdapter(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          SizedBox(height: 48.resH), // Spacing from top
                          // Centered Logo
                          const AppLogoWidget(
                            size: 180,
                            showText: false, // Icon only on auth screen
                          ),

                          SizedBox(height: 32.resH),

                          // Instruction Text
                          Text(
                            'auth_number_intro'.tr(),
                            textAlign: TextAlign.center,
                            style: AppTypography.body1.copyWith(
                              color: AppColors.textSecondary,
                            ),
                          ),

                          SizedBox(height: 48.resH),

                          // Mobile Number Label
                          Align(
                            alignment: AlignmentDirectional.centerStart,
                            child: Text(
                              'auth_number_label'.tr(),
                              style: AppTypography.subtitle1.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),

                          const SizedBox(height: 8),

                          // Phone Input
                          CiroPhoneField(
                            onChanged: (fullNumber, isValid) {
                              setState(() {
                                _phoneNumber = fullNumber;
                                _isValid = isValid;
                              });
                            },
                          ),

                          SizedBox(height: 32.resH),
                        ],
                      ),
                    ),
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: Container(
                        alignment: Alignment.bottomCenter,
                        padding: EdgeInsets.only(bottom: 16.resH),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const AcceptTermsText(),
                            SizedBox(height: 16.resH),
                            PrimaryButton(
                              text: 'profile_change_phone_btn'.tr(),
                              isLoading: isLoading,
                              // The button is only enabled when the length is valid
                              onPressed: _isValid ? () => _onSendCode() : null,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
