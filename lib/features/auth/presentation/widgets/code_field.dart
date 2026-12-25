import 'package:flutter/material.dart';
import 'package:pinput/pinput.dart';

import '../../../../core/helpers/responsive.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_constants.dart';
import '../../../../core/theme/app_typography.dart';

/// Keeps [phoneNumber] together inside an Arabic sentence. Without it the plus
/// sign moves to the other end.
String leftToRight(String phoneNumber) => '\u2066$phoneNumber\u2069';

/// Six boxes for the code of a text message.
class CodeField extends StatelessWidget {
  const CodeField({super.key, required this.controller, this.onCompleted});

  static const length = 6;

  final TextEditingController controller;
  final ValueChanged<String>? onCompleted;

  @override
  Widget build(BuildContext context) {
    final theme = PinTheme(
      width: 50.resW,
      height: 56.resH,
      textStyle: AppTypography.headline2,
      decoration: BoxDecoration(
        color: AppColors.surface,
        border: Border.all(color: AppColors.primary, width: 1.5),
        borderRadius: BorderRadius.circular(AppConstants.defaultBorderRadius),
      ),
    );

    // A number reads from left to right in Arabic too.
    return Directionality(
      textDirection: TextDirection.ltr,
      child: Pinput(
        length: length,
        controller: controller,
        defaultPinTheme: theme,
        focusedPinTheme: theme.copyDecorationWith(
          border: Border.all(color: AppColors.primary, width: 2),
        ),
        submittedPinTheme: theme,
        onCompleted: onCompleted,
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
    );
  }
}
