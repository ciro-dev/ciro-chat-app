import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_callkit_incoming/entities/entities.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Somebody calls this phone. The same fields come from the socket, from a
/// push and back from the phone's own call screen.
class CallInvite {
  const CallInvite({
    required this.callId,
    required this.callerId,
    required this.callerName,
    this.callerAvatarUrl = '',
    this.isVideo = false,
    required this.ringUntil,
    this.accepted = false,
  });

  /// The same on every device and in every message about this call.
  final String callId;

  /// The caller's phone number.
  final String callerId;

  /// Empty when the server sent none.
  final String callerName;
  final String callerAvatarUrl;
  final bool isVideo;
  final DateTime ringUntil;

  /// The user already answered on the phone's own call screen.
  final bool accepted;

  /// How long a phone rings when the server does not say it.
  static const defaultRing = Duration(seconds: 45);

  /// From the socket event or the push. In a push every value is text.
  /// Null when the fields that are needed to answer are missing.
  static CallInvite? fromData(Map<String, dynamic> data, {DateTime? now}) {
    final callId = data['callId']?.toString() ?? '';
    final callerId = data['callerId']?.toString() ?? '';
    if (callId.isEmpty || callerId.isEmpty) return null;
    final ringMs = int.tryParse('${data['ringMs']}');
    return CallInvite(
      callId: callId,
      callerId: callerId,
      callerName: data['callerName']?.toString() ?? '',
      callerAvatarUrl: data['callerAvatarUrl']?.toString() ?? '',
      isVideo: data['isVideo']?.toString() == 'true',
      ringUntil: (now ?? DateTime.now()).add(
        ringMs == null ? defaultRing : Duration(milliseconds: ringMs),
      ),
    );
  }

  /// From the phone's own call screen. Null for a call that did not come from
  /// [toExtra]: an outgoing call or a group call.
  static CallInvite? fromNative(CallKitParams params) {
    final extra = params.extra ?? const {};
    final callerId = extra['callerId']?.toString() ?? '';
    final ringUntil = int.tryParse('${extra['ringUntil']}');
    if (callerId.isEmpty || ringUntil == null) return null;
    return CallInvite(
      // An iPhone writes UUIDs in capitals.
      callId: params.id.toLowerCase(),
      callerId: callerId,
      callerName: extra['callerName']?.toString() ?? '',
      callerAvatarUrl: extra['callerAvatarUrl']?.toString() ?? '',
      isVideo: extra['isVideo']?.toString() == 'true',
      ringUntil: DateTime.fromMillisecondsSinceEpoch(ringUntil),
      accepted: params.isAccepted,
    );
  }

  /// What the phone's call screen keeps for us. Only texts, because the
  /// values travel through Android bundles and JSON. `AppDelegate.swift`
  /// writes the same keys.
  Map<String, dynamic> toExtra() => {
    'callerId': callerId,
    'callerName': callerName,
    'callerAvatarUrl': callerAvatarUrl,
    'isVideo': '$isVideo',
    'ringUntil': '${ringUntil.millisecondsSinceEpoch}',
  };

  Duration ringLeft([DateTime? now]) {
    final left = ringUntil.difference(now ?? DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  /// Whether it can still be going on. An answered call gets some time more,
  /// because the app may only be starting.
  bool isLive([DateTime? now]) {
    final end = accepted
        ? ringUntil.add(const Duration(seconds: 30))
        : ringUntil;
    return end.isAfter(now ?? DateTime.now());
  }
}

/// The calls that are over, kept on the phone: pushes arrive in any order and
/// in another isolate, and a call that has ended must not ring again.
abstract final class EndedCalls {
  static const _key = 'ended_calls';
  static const _kept = 20;

  static Future<void> add(String callId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      final ids = prefs.getStringList(_key) ?? const [];
      if (ids.contains(callId)) return;
      await prefs.setStringList(_key, [callId, ...ids.take(_kept - 1)]);
    } catch (e) {
      debugPrint('[Call] ended call not kept: $e');
    }
  }

  static Future<Set<String>> all() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
      return (prefs.getStringList(_key) ?? const []).toSet();
    } catch (e) {
      debugPrint('[Call] ended calls not read: $e');
      return const {};
    }
  }
}

/// The texts on the phone's own call screen, in the language of the app. Works
/// without a widget tree: a push also shows a call while the app is closed.
class CallTexts {
  const CallTexts({
    required this.accept,
    required this.decline,
    required this.missed,
    required this.unknownCaller,
  });

  final String accept;
  final String decline;
  final String missed;
  final String unknownCaller;

  static Future<CallTexts> load() async {
    var texts = const <String, dynamic>{};
    try {
      final prefs = await SharedPreferences.getInstance();
      // Where easy_localization keeps the chosen language.
      final arabic = prefs.getString('locale')?.startsWith('ar') ?? false;
      texts =
          jsonDecode(
                await rootBundle.loadString(
                  'assets/translations/${arabic ? 'ar' : 'en'}.json',
                ),
              )
              as Map<String, dynamic>;
    } catch (e) {
      debugPrint('[Call] call texts not loaded: $e');
    }
    String text(String key, String fallback) =>
        texts[key] as String? ?? fallback;
    return CallTexts(
      accept: text('call_action_accept', 'Accept'),
      decline: text('call_action_decline', 'Decline'),
      missed: text('call_missed', 'Missed call'),
      unknownCaller: text('call_unknown_caller', 'Unknown'),
    );
  }
}
