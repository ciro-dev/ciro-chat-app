import 'package:ciro_chat_app/core/services/call_invite.dart';
import 'package:ciro_chat_app/core/services/callkit_service.dart';
import 'package:flutter_callkit_incoming/entities/entities.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final now = DateTime(2026, 1, 1, 12);
  const id = '3f2b8f6e-7d11-4c5c-9a5e-0f3b6a1c2d3e';

  // Firebase sends every value as text.
  const push = {
    'type': 'call',
    'callId': id,
    'callerId': '+966500000001',
    'callerName': 'Anna',
    'callerAvatarUrl': '',
    'isVideo': 'true',
    'ringMs': '30000',
  };

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('reads the same call from the socket and from a push', () {
    final fromPush = CallInvite.fromData(push, now: now)!;
    final fromSocket = CallInvite.fromData({
      ...push,
      'isVideo': true,
      'ringMs': 30000,
    }, now: now)!;

    for (final invite in [fromPush, fromSocket]) {
      expect(invite.callId, id);
      expect(invite.callerId, '+966500000001');
      expect(invite.isVideo, isTrue);
      expect(invite.ringLeft(now), const Duration(seconds: 30));
    }
  });

  test('without an id or a caller there is no call to answer', () {
    expect(CallInvite.fromData({...push, 'callId': ''}), isNull);
    expect(CallInvite.fromData({...push}..remove('callerId')), isNull);
  });

  test('comes back complete from the call screen of the phone', () async {
    final invite = CallInvite.fromData(push)!;
    final params = await incomingCallParams(invite);
    expect(params.nameCaller, 'Anna');
    expect(params.duration, inInclusiveRange(29000, 30000));

    // An iPhone writes the id in capitals. The plugin carries JSON.
    final back = CallInvite.fromNative(
      CallKitParams.fromJson({
        ...params.toJson(),
        'id': id.toUpperCase(),
        'isAccepted': true,
      }),
    )!;
    expect(back.callId, id);
    expect(back.callerId, invite.callerId);
    expect(back.isVideo, isTrue);
    expect(back.accepted, isTrue);
    expect(
      back.ringUntil.millisecondsSinceEpoch,
      invite.ringUntil.millisecondsSinceEpoch,
    );
  });

  test('a call that the app placed itself is no invite', () async {
    final params = buildCallKitParams(
      callId: id,
      name: 'Badr',
      isVideo: false,
      texts: await CallTexts.load(),
    );
    expect(CallInvite.fromNative(params), isNull);
  });

  test('an old call is over, an answered one has some time more', () {
    CallInvite invite({required bool accepted}) => CallInvite(
      callId: id,
      callerId: '+966500000001',
      callerName: 'Anna',
      ringUntil: now,
      accepted: accepted,
    );
    final later = now.add(const Duration(seconds: 10));
    expect(invite(accepted: false).isLive(later), isFalse);
    expect(invite(accepted: true).isLive(later), isTrue);
    expect(
      invite(accepted: true).isLive(now.add(const Duration(minutes: 1))),
      isFalse,
    );
  });

  test('the call screen follows the language of the app', () async {
    expect((await CallTexts.load()).accept, 'Accept');
    SharedPreferences.setMockInitialValues({'locale': 'ar'});
    expect((await CallTexts.load()).accept, 'قبول');
  });

  test('remembers only the last calls that ended', () async {
    for (var i = 0; i < 25; i++) {
      await EndedCalls.add('call-$i');
    }
    final ended = await EndedCalls.all();
    expect(ended, hasLength(20));
    expect(ended, contains('call-24'));
    expect(ended, isNot(contains('call-0')));
  });
}
