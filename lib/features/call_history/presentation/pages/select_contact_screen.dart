import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../../core/helpers/responsive.dart';
import '../../../../core/routing/app_router.dart';

class SelectContactScreen extends StatelessWidget {
  const SelectContactScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: AppColors.textPrimary),
          onPressed: () => context.pop(),
        ),
        title: Text(
          'calls_select_title'.tr(),
          style: AppTypography.headline3.copyWith(fontWeight: FontWeight.w600),
        ),
      ),
      body: SafeArea(
        child: ListView(
          children: [
            ListTile(
              leading: CircleAvatar(
                backgroundColor: AppColors.primary,
                radius: 24.resR,
                child: const Icon(Icons.person_add, color: Colors.white),
              ),
              title: Text(
                'calls_select_new_contact'.tr(),
                style: AppTypography.subtitle2.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              onTap: () => context.push(AppRouterName.newContact),
            ),
            ListTile(
              leading: CircleAvatar(
                backgroundColor: AppColors.primary,
                radius: 24.resR,
                child: const Icon(Icons.dialpad, color: Colors.white),
              ),
              title: Text(
                'calls_select_call_number'.tr(),
                style: AppTypography.subtitle2.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              onTap: () => context.push(AppRouterName.dialpad),
            ),
          ],
        ),
      ),
    );
  }
}
