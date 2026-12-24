import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../domain/entities/talk_side.dart';

/// Green belongs to the user, blue to the other person.
extension TalkColors on TalkSide {
  Color get accent =>
      this == TalkSide.me ? AppColors.primaryDark : const Color(0xFF24597F);

  Color get nameColor =>
      this == TalkSide.me ? const Color(0xFF2C5F18) : const Color(0xFF24597F);

  /// The button while it is held, and the ring around it.
  Color get held =>
      this == TalkSide.me ? const Color(0xFF2C5F18) : const Color(0xFF1B4766);

  Color get ring =>
      this == TalkSide.me ? const Color(0xFFCFE8C4) : const Color(0xFFC3DCF1);

  Color get bubble =>
      this == TalkSide.me ? AppColors.primaryLight : AppColors.secondaryLight;
}
