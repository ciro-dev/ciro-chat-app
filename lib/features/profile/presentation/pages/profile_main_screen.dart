import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:easy_localization/easy_localization.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/routing/app_router.dart';
import '../../../../core/theme/app_constants.dart';
import '../../../../core/utils/share_text.dart';
import '../../../family_allowance/presentation/bloc/parent_wallet_cubit.dart';
import '../../../payment/presentation/widgets/buy_minutes_link.dart';
import '../bloc/profile_cubit.dart';
import '../widgets/profile_completion_bar.dart';
import '../widgets/profile_header.dart';
import '../widgets/wallet_card.dart';

class ProfileMainScreen extends StatelessWidget {
  const ProfileMainScreen({super.key});

  @override
  Widget build(BuildContext context) => AppConstants.moneyFeatures
      ? BlocProvider(
          create: (_) => getIt<ParentWalletCubit>()..start(),
          child: const ProfileMainView(),
        )
      : const ProfileMainView();
}

@visibleForTesting
class ProfileMainView extends StatefulWidget {
  const ProfileMainView({super.key});

  @override
  State<ProfileMainView> createState() => _ProfileMainViewState();
}

class _ProfileMainViewState extends State<ProfileMainView> {
  @override
  void initState() {
    super.initState();
    context.read<ProfileCubit>().load();
  }

  @override
  Widget build(BuildContext context) {
    // Explicitly subscribe to locale changes so the screen rebuilds immediately
    context.locale;

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        title: Text(
          'profile_title'.tr(),
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            color: Colors.black,
            fontSize: 28,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.qr_code_2, color: Colors.black87, size: 32),
            onPressed: () {
              context.push(AppRouterName.qrCode);
            },
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            const ProfileHeader(),
            const SizedBox(height: 24),

            // Wallet Card
            if (AppConstants.moneyFeatures) ...[
              GestureDetector(
                onTap: () {
                  context.push(AppRouterName.wallet);
                },
                child: BlocBuilder<ParentWalletCubit, ParentWalletState>(
                  builder: (context, state) => WalletCard(state: state),
                ),
              ),
              const SizedBox(height: 16),
            ],

            // Profile Completion Bar
            BlocSelector<ProfileCubit, ProfileState, int?>(
              selector: (state) => state.profile?.completionPercentage,
              builder: (context, percentage) => percentage == null
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.only(bottom: 16),
                      child: ProfileCompletionBar(percentage: percentage),
                    ),
            ),

            // Settings List
            _buildSettingsItem(
              icon: Icons.call_outlined,
              title: 'nav_calls'.tr(),
              onTap: () => context.push(AppRouterName.calls),
            ),
            BuyMinutesLink(
              from: BuyMinutesFrom.profile,
              builder: (_, open) => _buildSettingsItem(
                icon: Icons.translate,
                title: 'buy_minutes.profile_title'.tr(),
                subtitle: 'buy_minutes.profile_subtitle'.tr(),
                onTap: open,
              ),
            ),
            const _InviteFriend(),
            _buildSettingsItem(
              icon: Icons.language,
              title: 'profile_language'.tr(),
              subtitle: 'profile_language_subtitle'.tr(),
              onTap: () => context.push(AppRouterName.language),
            ),
            _buildSettingsItem(
              icon: Icons.lock_outline,
              title: 'profile_privacy'.tr(),
              subtitle: 'profile_privacy_subtitle'.tr(),
              onTap: () {
                context.push(AppRouterName.privacy);
              },
            ),
            _buildSettingsItem(
              icon: Icons.notifications_none_outlined,
              title: 'profile_notifications'.tr(),
              subtitle: 'profile_notifications_subtitle'.tr(),
              onTap: () {
                context.push(AppRouterName.notifications);
              },
            ),
            _buildSettingsItem(
              icon: Icons.settings_phone_outlined,
              title: 'profile_change_phone'.tr(),
              onTap: () {
                context.push(AppRouterName.changePhone);
              },
            ),
            _buildSettingsItem(
              icon: Icons.help_outline,
              title: 'profile_help_feedback'.tr(),
              subtitle: 'profile_help_feedback_subtitle'.tr(),
              onTap: () => context.push(AppRouterName.helpFeedback),
            ),
            _buildSettingsItem(
              icon: Icons.logout,
              title: 'profile_logout'.tr(),
              iconColor: Colors.red,
              titleColor: Colors.red,
              iconBackgroundColor: const Color(0xFFFFF0F0),
              showTrailing: false,
              onTap: () {
                context.push(AppRouterName.logout);
              },
            ),
            _buildSettingsItem(
              icon: Icons.delete_forever_outlined,
              title: 'delete_account.title'.tr(),
              iconColor: Colors.red,
              titleColor: Colors.red,
              iconBackgroundColor: const Color(0xFFFFF0F0),
              onTap: () => context.push(AppRouterName.deleteAccount),
            ),
            const SizedBox(height: 32),
          ],
        ),
      ),
    );
  }

  Widget _buildSettingsItem({
    required IconData icon,
    required String title,
    String? subtitle,
    required VoidCallback onTap,
    Color? iconColor,
    Color? titleColor,
    Color? iconBackgroundColor,
    bool showTrailing = true,
  }) => _SettingsItem(
    icon: icon,
    title: title,
    subtitle: subtitle,
    onTap: onTap,
    iconColor: iconColor,
    titleColor: titleColor,
    iconBackgroundColor: iconBackgroundColor,
    showTrailing: showTrailing,
  );
}

/// Shares the link of the user's own profile. Hidden until there is one.
class _InviteFriend extends StatelessWidget {
  const _InviteFriend();

  @override
  Widget build(BuildContext context) =>
      BlocSelector<ProfileCubit, ProfileState, String>(
        selector: (state) => state.profile?.profileLink ?? '',
        builder: (context, link) => link.isEmpty
            ? const SizedBox.shrink()
            : _SettingsItem(
                icon: Icons.person_add_outlined,
                title: 'profile_invite_friend'.tr(),
                subtitle: 'profile_invite_friend_subtitle'.tr(),
                onTap: () => shareText(
                  context,
                  'profile_share_text'.tr(namedArgs: {'link': link}),
                ),
              ),
      );
}

class _SettingsItem extends StatelessWidget {
  const _SettingsItem({
    required this.icon,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.iconColor,
    this.titleColor,
    this.iconBackgroundColor,
    this.showTrailing = true,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;
  final Color? iconColor;
  final Color? titleColor;
  final Color? iconBackgroundColor;
  final bool showTrailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Material(
        color: Colors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: Colors.grey.withAlpha(51)),
        ),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 4,
          ),
          leading: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: iconBackgroundColor ?? Colors.grey[100],
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: iconColor ?? Colors.black87, size: 24),
          ),
          title: Text(
            title,
            style: TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 16,
              color: titleColor ?? Colors.black87,
            ),
          ),
          subtitle: subtitle != null
              ? Text(
                  subtitle!,
                  style: TextStyle(color: Colors.grey[500], fontSize: 13),
                )
              : null,
          trailing: showTrailing
              ? const Icon(Icons.chevron_right, color: Colors.grey, size: 24)
              : null,
          onTap: onTap,
        ),
      ),
    );
  }
}
