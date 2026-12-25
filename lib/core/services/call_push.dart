import 'dart:io' show Platform;

import 'package:flutter/foundation.dart';
import 'package:flutter_callkit_incoming/entities/entities.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';

import 'background_delivery.dart';
import 'call_invite.dart';
import 'callkit_service.dart';

/// Android: what a call push does while the app is in the background or closed.
/// Runs in the isolate of Firebase: no `getIt`, no UI. An iPhone gets its call
/// pushes in `AppDelegate.swift`.

/// `callEnded` reasons after which the person missed a call. The others mean
/// that they answered or declined on another device.
const missedCallReasons = {
  'caller_canceled',
  'caller_disconnected',
  'no_answer',
};

/// `type: "call"`: rings, unless the call is already over.
Future<void> ringFromPush(Map<String, dynamic> data) async {
  final invite = CallInvite.fromData(data);
  if (invite == null || !invite.isLive()) return;
  try {
    if ((await EndedCalls.all()).contains(invite.callId)) return;
    // With the app closed, nobody else hears that the user declines.
    if (Platform.isAndroid && !mainIsolateAlive) {
      await FlutterCallkitIncoming.onBackgroundMessage(
        onCallActionInBackground,
      );
    }
    await FlutterCallkitIncoming.showCallkitIncoming(
      await incomingCallParams(invite),
    );
    // So that declining needs one request, not two.
    if (!mainIsolateAlive) await backgroundAccessToken();
  } catch (e) {
    debugPrint('[Call] ringing from a push failed: $e');
  }
}

/// `type: "callCancelled"`: stops ringing, and says so when it was missed. The
/// phone that answered gets this push too, and goes on with its call.
Future<void> stopRingingFromPush(Map<String, dynamic> data) async {
  final callId = data['callId']?.toString() ?? '';
  if (callId.isEmpty) return;
  try {
    final call = (await FlutterCallkitIncoming.activeCalls())
        .where((c) => c.id == callId)
        .firstOrNull;
    if (call?.isAccepted ?? false) return;
    // Kept also when nothing rings: the call push can still be on its way.
    await EndedCalls.add(callId);
    final invite = call == null ? null : CallInvite.fromNative(call);
    if (invite == null) return;
    final params = await incomingCallParams(invite);
    await FlutterCallkitIncoming.hideCallkitIncoming(params);
    if (missedCallReasons.contains(data['reason'])) {
      await FlutterCallkitIncoming.showMissCallNotification(params);
    }
  } catch (e) {
    debugPrint('[Call] stopping a call from a push failed: $e');
  }
}

/// The user pressed a button of the ringing call while the app was closed.
/// Answering opens the app, which finds the call by itself.
@pragma('vm:entry-point')
Future<void> onCallActionInBackground(CallEvent event) async {
  if (event is! CallEventActionCallDecline) return;
  final callId = event.callKitParams.id;
  if ((await EndedCalls.all()).contains(callId)) return;
  await EndedCalls.add(callId);
  await declineCallInBackground(callId);
}
