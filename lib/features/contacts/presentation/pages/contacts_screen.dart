import 'package:ciro_chat_app/core/routing/app_router.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:ciro_chat_app/core/helpers/responsive.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_typography.dart';
import '../../../chat/domain/entities/chat_session.dart';
import '../../../chat/presentation/widgets/chat_tile_widget.dart';
import '../../../chat/presentation/bloc/chat_cubit.dart';
import '../../data/contacts_service.dart';
import '../widgets/contacts_access_view.dart';

import 'package:permission_handler/permission_handler.dart';

class ContactsScreen extends StatefulWidget {
  const ContactsScreen({Key? key}) : super(key: key);

  @override
  State<ContactsScreen> createState() => _ContactsScreenState();
}

class _ContactsScreenState extends State<ContactsScreen> {
  bool _allowed = true;

  @override
  void initState() {
    super.initState();
    context.read<ChatCubit>().silentSyncContacts().then((allowed) {
      if (mounted && !allowed) setState(() => _allowed = false);
    });
  }

  Future<void> _startPrivateChat(ChatSession targetUser) async {
    // Navigate INSTANTLY — zero blocking API calls here.
    // copyWith semantics:
    //   id = ''                        → signals ChatRoomScreen to take the JIT path
    //   contactUserId = targetUser.id  → preserves the MongoDB User _id so ChatCubit
    //                                    can call createRoom(contactUserId) on first Send
    if (mounted) {
      context.pushReplacement(
        AppRouterName.chatRoom,
        extra: targetUser.copyWith(id: '', contactUserId: targetUser.id),
      );
    }
  }

  void _onAnswer(ContactsAnswer answer) {
    if (answer == ContactsAnswer.allowed) {
      setState(() => _allowed = true);
    } else if (answer == ContactsAnswer.refusedForGood) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('contacts.refused'.tr()),
          action: SnackBarAction(
            label: 'calls_open_settings'.tr(),
            onPressed: openAppSettings,
          ),
        ),
      );
    }
  }

  Widget _buildShimmer() {
    return ListView.separated(
      itemCount: 8,
      separatorBuilder: (context, index) => Divider(height: 1, indent: 80.resW),
      itemBuilder: (context, index) => ListTile(
        leading: CircleAvatar(
          backgroundColor: Colors.grey[200],
          radius: 24.resW,
        ),
        title: Container(
          height: 14.resH,
          width: double.infinity,
          color: Colors.grey[200],
        ),
        subtitle: Container(
          height: 12.resH,
          width: 100.resW,
          color: Colors.grey[200],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text(
          'contacts.select'.tr(),
          style: AppTypography.headline2.copyWith(color: Colors.black),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: Colors.black, size: 24.resW),
          onPressed: () => context.pop(),
        ),
      ),
      body: !_allowed
          ? ContactsAccessView(onAnswer: _onAnswer)
          : StreamBuilder<List<ChatSession>>(
              stream: context.read<ChatCubit>().watchLocalContacts,
              builder: (context, snapshot) {
                if (snapshot.connectionState == ConnectionState.waiting &&
                    !snapshot.hasData) {
                  return _buildShimmer();
                }

                final contacts = snapshot.data ?? [];

                if (contacts.isEmpty) {
                  return Center(
                    child: Text(
                      'contacts.nobody'.tr(),
                      textAlign: TextAlign.center,
                      style: AppTypography.body1.copyWith(
                        color: AppColors.textSecondary,
                      ),
                    ),
                  );
                }

                return ListView.separated(
                  itemCount: contacts.length,
                  separatorBuilder: (context, index) => Divider(
                    height: 1,
                    color: AppColors.divider.withOpacity(0.5),
                    indent: 80.resW,
                  ),
                  itemBuilder: (context, index) {
                    final user = contacts[index];
                    return ChatTileWidget(
                      chat: user,
                      onTap: () => _startPrivateChat(user),
                      currentUserId: context.read<ChatCubit>().currentUserId,
                    );
                  },
                );
              },
            ),
    );
  }
}
