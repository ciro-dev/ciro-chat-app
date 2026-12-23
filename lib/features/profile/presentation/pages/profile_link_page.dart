import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_router.dart';
import '../../../../core/routing/safe_pop.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../auth/presentation/widgets/primary_button.dart';
import '../../../chat/presentation/bloc/chat_cubit.dart';
import '../../domain/entities/public_profile.dart';
import '../bloc/ciro_id_lookup_cubit.dart';
import '../bloc/profile_cubit.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/profile_failure_text.dart';
import '../widgets/profile_header.dart';

/// The user behind a profile link: a scanned QR code, or a link opened from
/// outside the app.
class ProfileLinkPage extends StatelessWidget {
  const ProfileLinkPage({super.key, required this.ciroId, required this.code});

  final String ciroId;
  final String code;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.black),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.popOrGo(AppRouterName.home),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: BlocBuilder<CiroIdLookupCubit, CiroIdLookupState>(
            builder: (context, state) {
              final profile = state.profile;
              if (profile != null) return _UserCard(profile: profile);
              final failure = state.failure;
              if (failure == null) return const ProfileLoading();
              if (state.notFound) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'profile_user_not_found'.tr(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: Colors.black87,
                        fontSize: 16,
                      ),
                    ),
                  ),
                );
              }
              return ProfileLoadError(
                failure: failure,
                onRetry: () =>
                    context.read<CiroIdLookupCubit>().find(ciroId, code),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _UserCard extends StatefulWidget {
  const _UserCard({required this.profile});

  final PublicProfile profile;

  @override
  State<_UserCard> createState() => _UserCardState();
}

class _UserCardState extends State<_UserCard> {
  bool _openingChat = false;
  bool _chatFailed = false;

  Future<void> _openChat() async {
    if (_openingChat) return;
    setState(() {
      _openingChat = true;
      _chatFailed = false;
    });
    final room = await context.read<ChatCubit>().resolvePrivateRoom(
      widget.profile.id,
    );
    if (!mounted) return;
    setState(() {
      _openingChat = false;
      _chatFailed = room == null;
    });
    if (room != null) context.push(AppRouterName.chatRoom, extra: room);
  }

  @override
  Widget build(BuildContext context) {
    final profile = widget.profile;
    final isMe = context.select<ProfileCubit, bool>(
      (cubit) => cubit.state.profile?.id == profile.id,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        ProfileAvatar(
          avatarUrl: profile.avatarUrl,
          name: profile.name,
          radius: 40,
        ),
        const SizedBox(height: 12),
        Text(
          profile.name,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: Colors.black87,
          ),
        ),
        const SizedBox(height: 4),
        CiroIdLine(ciroId: profile.ciroId),
        if (profile.bio.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            profile.bio,
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 14, color: Colors.grey[700]),
          ),
        ],
        const SizedBox(height: 24),
        if (_chatFailed) ...[
          Text(
            'profile_user_chat_failed'.tr(),
            textAlign: TextAlign.center,
            style: const TextStyle(color: AppColors.error, fontSize: 13),
          ),
          const SizedBox(height: 8),
        ],
        if (isMe)
          Text(
            'profile_qr_own_code'.tr(),
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 14, color: Colors.black87),
          )
        else
          PrimaryButton(
            text: 'profile_user_message'.tr(),
            isLoading: _openingChat,
            onPressed: _openChat,
          ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () => context.push(
            AppRouterName.creatorProfile.replaceFirst(':id', profile.id),
          ),
          style: TextButton.styleFrom(
            foregroundColor: AppColors.primary,
            minimumSize: const Size(double.infinity, 48),
          ),
          child: Text(
            'profile_user_view_profile'.tr(),
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}
