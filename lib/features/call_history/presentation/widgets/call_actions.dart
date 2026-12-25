import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_router.dart';
import '../../../../core/routing/safe_pop.dart';
import '../../../chat/domain/entities/chat_session.dart';
import '../../../chat/presentation/bloc/chat_cubit.dart';
import '../../../video_call/presentation/bloc/call_cubit.dart';
import '../../domain/entities/call_history_record.dart';

void showCallMessage(BuildContext context, String key) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(key.tr())));
}

/// Whether a new call can start. Says so when another call is running; a
/// second tap while the first call is starting is ignored quietly.
bool _canStartCall(BuildContext context) {
  final state = context.read<CallCubit>().state;
  if (state is CallIdle || state is CallEnded) return true;
  if (state is CallActive) showCallMessage(context, 'calls_busy');
  return false;
}

/// Calls the user registered with [phone].
void callNumber(
  BuildContext context, {
  required String phone,
  required String name,
  String avatarUrl = '',
  required bool isVideo,
}) {
  if (!_canStartCall(context)) return;
  context.read<CallCubit>().initiateCall(
    targetUserId: phone,
    targetName: name,
    targetAvatarUrl: avatarUrl,
    isVideo: isVideo,
  );
}

/// Calls back the person or the group of [record].
void callBack(
  BuildContext context,
  CallHistoryRecord record, {
  required bool isVideo,
}) {
  if (record.contactUserId.isEmpty) {
    showCallMessage(context, 'calls_failed');
    return;
  }
  if (!record.isGroup) {
    // For a 1:1 call, contactUserId is the other person's phone number.
    callNumber(
      context,
      phone: record.contactUserId,
      name: record.contactName,
      avatarUrl: record.avatarUrl ?? '',
      isVideo: isVideo,
    );
    return;
  }
  if (!_canStartCall(context)) return;
  context.read<CallCubit>().startGroupCall(
    chatRoomId: record.contactUserId,
    isVideo: isVideo,
  );
}

/// Opens the chat with the person or the group of [record].
Future<void> openChatOf(BuildContext context, CallHistoryRecord record) async {
  final chat = await _chatOf(context.read<ChatCubit>(), record);
  if (!context.mounted || !context.isRouteCurrent) return;
  if (chat != null) {
    unawaited(context.push(AppRouterName.chatRoom, extra: chat));
  } else {
    showCallMessage(
      context,
      record.isGroup ? 'calls_group_unavailable' : 'calls_chat_unavailable',
    );
  }
}

Future<ChatSession?> _chatOf(ChatCubit cubit, CallHistoryRecord record) async {
  if (record.contactUserId.isEmpty) return null;
  if (record.isGroup) return cubit.getRoomById(record.contactUserId);

  Future<List<ChatSession>> firstOf(Stream<List<ChatSession>> stream) =>
      stream.first.timeout(const Duration(seconds: 2), onTimeout: () => []);

  final phone = record.contactUserId;
  for (final chat in await firstOf(cubit.recentChatsStream)) {
    if (chat.type == ChatRoomType.PRIVATE && chat.phoneNumber == phone) {
      return chat;
    }
  }
  // No chat yet: the room is created with the first message, as it is from
  // the contacts screen.
  for (final contact in await firstOf(cubit.watchLocalContacts)) {
    if (contact.phoneNumber == phone) {
      return contact.copyWith(id: '', contactUserId: contact.id);
    }
  }
  return null;
}
