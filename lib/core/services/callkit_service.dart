import 'dart:async';
import 'dart:io' show Platform;

import 'package:ciro_chat_app/core/services/call_invite.dart';
import 'package:ciro_chat_app/core/services/voip_push.dart';
import 'package:ciro_chat_app/core/utils/url_utils.dart';
import 'package:device_info_plus/device_info_plus.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_callkit_incoming/entities/entities.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:injectable/injectable.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Native action stream — CallCubit consumes these once and maps to its actions.
// ─────────────────────────────────────────────────────────────────────────────

sealed class CallKitAction {
  final String callId;

  /// The call, when it is a 1:1 call to this phone. The app may hear of it
  /// here first: a push shows it without the app.
  final CallInvite? invite;
  const CallKitAction(this.callId, [this.invite]);
}

/// The phone shows a call and rings.
class CallKitRinging extends CallKitAction {
  const CallKitRinging(super.callId, [super.invite]);
}

class CallKitAccept extends CallKitAction {
  const CallKitAccept(super.callId, [super.invite]);
}

class CallKitDecline extends CallKitAction {
  const CallKitDecline(super.callId, [super.invite]);
}

class CallKitEnd extends CallKitAction {
  const CallKitEnd(super.callId);
}

class CallKitMute extends CallKitAction {
  final bool muted;
  const CallKitMute(super.callId, this.muted);
}

class CallKitTimeout extends CallKitAction {
  const CallKitTimeout(super.callId);
}

abstract class CallKitService {
  Future<void> showIncoming({
    required String callId,
    required String callerName,
    String? callerAvatarUrl,
    required bool isVideo,
  });

  /// Rings for a 1:1 call. Everything that is needed to answer it stays with
  /// the phone's call screen, also when the app is closed meanwhile.
  Future<void> ring(CallInvite invite);

  /// The user answered in the app: the phone's own screen stops ringing.
  Future<void> answered(CallInvite invite);

  /// Tells the user about a call that ended before they answered. Only where
  /// the phone does not do it by itself.
  Future<void> showMissed(CallInvite invite);

  /// The 1:1 calls that the phone shows now and that are not over.
  Future<List<CallInvite>> activeCalls();

  /// The calls that the user declined before the app listened, once.
  Future<List<String>> takeDeclined();

  Future<void> startOutgoing({
    required String callId,
    required String calleeName,
    required bool isVideo,
  });

  Future<void> setConnected(String callId);
  Future<void> endCall(String callId);
  Future<void> endAllCalls();

  /// Mirrors an in-app mute toggle onto the native call session (C1, bidirectional).
  Future<void> reportMute(String callId, bool muted);

  Stream<CallKitAction> get actions;
}

/// Wraps `flutter_callkit_incoming` for native 1:1 call presentation
/// (FR-VoIP-01/02/12/13). Best-effort: every call is wrapped so a platform
/// failure logs and is swallowed — it MUST NOT crash or block a call
/// (Constitution §VII, mirrors [CallAudioSessionService]).
@LazySingleton(as: CallKitService)
class CallKitServiceImpl implements CallKitService {
  final _controller = StreamController<CallKitAction>.broadcast();
  StreamSubscription<CallEvent?>? _eventSub;

  /// callIds for which a native incoming UI is currently shown — guards against
  /// duplicate/retried signals stacking two screens (E2 — FR idempotency).
  final Set<String> _activeIncoming = {};

  /// CallKit is non-functional on the iOS Simulator: `showCallkitIncoming`
  /// immediately fires a spurious `CallEventActionCallDecline` (no user action),
  /// which would reject the call and tear it down on the caller too. Gate all
  /// native calls behind "is this a physical device" so the app falls back to
  /// its in-app call UI on the simulator. Resolved once, cached.
  late final Future<bool> _callKitSupported = _resolveCallKitSupported();

  Future<bool> _resolveCallKitSupported() async {
    // Android emulators handle CallKit fine; only iOS simulators are broken.
    if (!Platform.isIOS) return true;
    try {
      final info = await DeviceInfoPlugin().iosInfo;
      if (!info.isPhysicalDevice) {
        debugPrint(
          '[CallKitService] iOS Simulator detected — CallKit disabled, using in-app UI.',
        );
      }
      return info.isPhysicalDevice;
    } catch (e) {
      debugPrint(
        '[CallKitService] device check failed, assuming CallKit supported: $e',
      );
      return true;
    }
  }

  CallKitServiceImpl() {
    _bindEvents();
  }

  @override
  Stream<CallKitAction> get actions => _controller.stream;

  void _bindEvents() {
    _eventSub = FlutterCallkitIncoming.onEvent.listen(
      (event) {
        debugPrint('[CallKitService] onEvent ${event.runtimeType}');
        switch (event) {
          case CallEventActionCallIncoming(:final callKitParams):
            _controller.add(
              CallKitRinging(
                callKitParams.id,
                CallInvite.fromNative(callKitParams),
              ),
            );
            break;
          case CallEventActionCallAccept(:final callKitParams):
            _controller.add(
              CallKitAccept(
                callKitParams.id,
                CallInvite.fromNative(callKitParams),
              ),
            );
            break;
          case CallEventActionCallDecline(:final callKitParams):
            _activeIncoming.remove(callKitParams.id);
            _controller.add(
              CallKitDecline(
                callKitParams.id,
                CallInvite.fromNative(callKitParams),
              ),
            );
            break;
          case CallEventActionCallEnded(:final callKitParams):
            _activeIncoming.remove(callKitParams.id);
            _controller.add(CallKitEnd(callKitParams.id));
            break;
          case CallEventActionCallTimeout(:final id):
            _activeIncoming.remove(id);
            _controller.add(CallKitTimeout(id));
            break;
          case CallEventActionCallToggleMute(:final id, :final isMuted):
            _controller.add(CallKitMute(id, isMuted));
            break;
          default:
            break;
        }
      },
      // flutter_callkit_incoming 3.1.3 throws a FormatException while decoding
      // some native events (notably ACTION_CALL_TOGGLE_AUDIO_SESSION, whose
      // `isActive` arrives null on iOS — the package even mislabels it "id is
      // null"). Without this handler the throw surfaces as an unhandled zone
      // exception on every call. We don't consume that event, so swallow &
      // log — best-effort, never crash a call (Constitution §VII).
      onError: (Object e, StackTrace st) {
        debugPrint('[CallKitService] onEvent decode error (ignored): $e');
      },
    );
  }

  @override
  Future<void> showIncoming({
    required String callId,
    required String callerName,
    String? callerAvatarUrl,
    required bool isVideo,
  }) => _show(
    callId,
    () async => buildCallKitParams(
      callId: callId,
      name: callerName,
      avatar: await callKitAvatar(callerAvatarUrl),
      isVideo: isVideo,
      texts: await CallTexts.load(),
    ),
  );

  @override
  Future<void> ring(CallInvite invite) =>
      _show(invite.callId, () => incomingCallParams(invite));

  Future<void> _show(
    String callId,
    Future<CallKitParams> Function() params,
  ) async {
    if (!await _callKitSupported) return;
    // E2: a repeated event for an already-shown call is a no-op.
    if (!_activeIncoming.add(callId)) return;
    try {
      await FlutterCallkitIncoming.showCallkitIncoming(await params());
    } catch (e) {
      _activeIncoming.remove(callId);
      debugPrint('[CallKitService] showing a call failed: $e');
    }
  }

  @override
  Future<void> answered(CallInvite invite) async {
    // CallKit hears of it in [setConnected].
    if (!Platform.isAndroid) return;
    try {
      await FlutterCallkitIncoming.hideCallkitIncoming(
        await incomingCallParams(invite),
      );
    } catch (e) {
      debugPrint('[CallKitService] answered failed: $e');
    }
  }

  @override
  Future<void> showMissed(CallInvite invite) async {
    // Android gets a push for it, see [stopRingingFromPush].
    if (!Platform.isIOS) return;
    try {
      final texts = await CallTexts.load();
      await FlutterLocalNotificationsPlugin().show(
        invite.callId.hashCode,
        invite.callerName.isEmpty ? texts.unknownCaller : invite.callerName,
        texts.missed,
        const NotificationDetails(
          iOS: DarwinNotificationDetails(threadIdentifier: 'calls'),
        ),
      );
    } catch (e) {
      debugPrint('[CallKitService] showMissed failed: $e');
    }
  }

  @override
  Future<List<CallInvite>> activeCalls() async {
    if (!await _callKitSupported) return const [];
    try {
      final calls = await FlutterCallkitIncoming.activeCalls();
      if (calls.isEmpty) return const [];
      final ended = await EndedCalls.all();
      return [
        for (final call in calls)
          if (CallInvite.fromNative(call) case final invite?
              when invite.isLive() && !ended.contains(invite.callId))
            invite,
      ];
    } catch (e) {
      debugPrint('[CallKitService] activeCalls failed: $e');
      return const [];
    }
  }

  @override
  Future<List<String>> takeDeclined() => VoipPush.takeDeclined();

  @override
  Future<void> startOutgoing({
    required String callId,
    required String calleeName,
    required bool isVideo,
  }) async {
    if (!await _callKitSupported) return;
    try {
      await FlutterCallkitIncoming.startCall(
        buildCallKitParams(
          callId: callId,
          name: calleeName,
          isVideo: isVideo,
          texts: await CallTexts.load(),
        ),
      );
    } catch (e) {
      debugPrint('[CallKitService] startOutgoing failed: $e');
    }
  }

  @override
  Future<void> setConnected(String callId) async {
    if (!await _callKitSupported) return;
    try {
      await FlutterCallkitIncoming.setCallConnected(callId);
    } catch (e) {
      debugPrint('[CallKitService] setConnected failed: $e');
    }
  }

  @override
  Future<void> endCall(String callId) async {
    _activeIncoming.remove(callId);
    if (!await _callKitSupported) return;
    try {
      await FlutterCallkitIncoming.endCall(callId);
    } catch (e) {
      debugPrint('[CallKitService] endCall failed: $e');
    }
  }

  @override
  Future<void> reportMute(String callId, bool muted) async {
    if (!await _callKitSupported) return;
    try {
      await FlutterCallkitIncoming.muteCall(callId, isMuted: muted);
    } catch (e) {
      debugPrint('[CallKitService] reportMute failed: $e');
    }
  }

  @override
  Future<void> endAllCalls() async {
    _activeIncoming.clear();
    if (!await _callKitSupported) return;
    try {
      await FlutterCallkitIncoming.endAllCalls();
    } catch (e) {
      debugPrint('[CallKitService] endAllCalls failed: $e');
    }
  }

  Future<void> dispose() async {
    await _eventSub?.cancel();
    await _controller.close();
  }
}

/// Absolute avatar URL for the native call UI, or null when there is none.
///
/// The FCM background isolate has not loaded `.env`, which [UrlUtils] needs for
/// a relative path. A failure only drops the picture: the call must still ring.
Future<String?> callKitAvatar(String? url) async {
  if (url == null || url.isEmpty) return null;
  try {
    final absolute = url.startsWith('http');
    if (!absolute && !dotenv.isInitialized) {
      await dotenv.load(fileName: '.env');
    }
    return UrlUtils.resolveMediaUrl(url);
  } catch (e) {
    debugPrint('[CallKit] avatar dropped: $e');
    return null;
  }
}

/// The phone's call screen for [invite].
Future<CallKitParams> incomingCallParams(CallInvite invite) async {
  final texts = await CallTexts.load();
  return buildCallKitParams(
    callId: invite.callId,
    name: invite.callerName.isEmpty ? texts.unknownCaller : invite.callerName,
    avatar: await callKitAvatar(invite.callerAvatarUrl),
    isVideo: invite.isVideo,
    texts: texts,
    ring: invite.ringLeft(),
    extra: invite.toExtra(),
  );
}

/// Builds the canonical [CallKitParams] for a Ciro call. Top-level so it can be
/// reused by the FCM background isolate (U1) without DI.
CallKitParams buildCallKitParams({
  required String callId,
  required String name,
  String? avatar,
  required bool isVideo,
  required CallTexts texts,
  Duration ring = CallInvite.defaultRing,
  Map<String, dynamic>? extra,
}) => CallKitParams(
  id: callId,
  nameCaller: name,
  appName: 'Ciro',
  avatar: avatar,
  handle: name,
  type: isVideo ? 1 : 0,
  duration: ring.inMilliseconds,
  extra: extra,
  missedCallNotification: NotificationParams(
    showNotification: true,
    isShowCallback: false,
    subtitle: texts.missed,
  ),
  // Without it the plugin starts a foreground service for the microphone when
  // the user answers. Android 14 closes the app for that while the user never
  // allowed the microphone. CallForegroundService keeps our calls alive.
  callingNotification: const NotificationParams(showNotification: false),
  android: AndroidParams(
    isCustomNotification: true,
    isShowLogo: false,
    ringtonePath: 'system_ringtone_default',
    backgroundColor: '#0955fa',
    actionColor: '#4CAF50',
    isShowCallID: false,
    textAccept: texts.accept,
    textDecline: texts.decline,
  ),
  ios: const IOSParams(
    handleType: 'generic',
    supportsVideo: true,
    maximumCallGroups: 1,
    maximumCallsPerCallGroup: 1,
    audioSessionMode: 'voiceChat',
    audioSessionActive: true,
    supportsDTMF: false,
    supportsHolding: true,
    supportsGrouping: false,
    supportsUngrouping: false,
    // 1:1 calls also surface in the iOS Phone app's Recents (revises the
    // original in-app-only Q2 decision). Android still does NOT write to
    // the native call log — that requires the sensitive WRITE_CALL_LOG
    // permission and Play Store justification (FR-VoIP-05 stays in-app
    // on Android only).
    includesCallsInRecents: true,
  ),
);
