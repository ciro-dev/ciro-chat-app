import 'dart:async';

import 'package:ciro_chat_app/core/network/socket_service.dart';
import 'package:ciro_chat_app/core/services/call_invite.dart';
import 'package:ciro_chat_app/core/services/callkit_service.dart';
import 'package:ciro_chat_app/features/call_history/domain/entities/call_history_record.dart';
import 'package:ciro_chat_app/features/call_history/domain/repositories/call_history_repository.dart';
import 'package:ciro_chat_app/features/video_call/domain/repositories/video_call_repository.dart';
import 'package:ciro_chat_app/features/video_call/presentation/bloc/call_cubit.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart' show Right, unit;
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// The server, as far as calls go. [open] is a new connection: the server
/// announces the call that still rings and then says that it is ready.
class _Socket extends Fake implements SocketService {
  @override
  bool isConnected = false;
  bool loggedIn = true;
  final sent = <String>[];
  int connects = 0;
  final _onConnect = <void Function()>[];

  @override
  void Function(Map<String, dynamic>)? onIncomingCall;
  @override
  void Function(Map<String, dynamic>)? onCallAccepted;
  @override
  void Function(Map<String, dynamic>)? onCallRejected;
  @override
  void Function(Map<String, dynamic>)? onCallError;
  @override
  void Function(Map<String, dynamic>)? onCallEnded;
  @override
  void Function(Map<String, dynamic>)? onCallHandledElsewhere;
  @override
  void Function(Map<String, dynamic>)? onIncomingGroupCall;
  @override
  void Function(Map<String, dynamic>)? onGroupCallParticipantJoined;
  @override
  void Function(Map<String, dynamic>)? onGroupCallParticipantLeft;
  @override
  void Function(Map<String, dynamic>)? onGroupCallRecordingStateChanged;
  @override
  void Function(String, String, String, String)? onScreenShareRejected;
  @override
  void Function(String, String, String, bool, bool)? onScreenShareStateChanged;
  @override
  void Function()? onReady;

  @override
  void addReconnectListener(void Function() listener) =>
      _onConnect.add(listener);
  @override
  Future<bool> connectWithSession({bool renew = false}) async {
    if (loggedIn) connects++;
    return loggedIn;
  }

  void open({Map<String, dynamic>? ringing}) {
    isConnected = true;
    for (final listener in _onConnect) {
      listener();
    }
    if (ringing != null) onIncomingCall!(ringing);
    onReady!();
  }

  @override
  void requestCall({required String targetUserId, bool isVideo = true}) =>
      sent.add('call $targetUserId');
  @override
  void acceptCall({required String callerId}) => sent.add('accept $callerId');
  @override
  void rejectCall({required String callerId}) => sent.add('reject $callerId');
  @override
  void endCall() => sent.add('end');
}

/// The phone's own call screen.
class _Phone extends Fake implements CallKitService {
  final events = StreamController<CallKitAction>.broadcast(sync: true);
  final log = <String>[];
  List<CallInvite> shown = [];
  List<String> declined = [];

  @override
  Stream<CallKitAction> get actions => events.stream;
  @override
  Future<void> ring(CallInvite invite) async => log.add('ring');
  @override
  Future<void> answered(CallInvite invite) async => log.add('answered');
  @override
  Future<void> showMissed(CallInvite invite) async => log.add('missed');
  @override
  Future<List<CallInvite>> activeCalls() async => shown;
  @override
  Future<List<String>> takeDeclined() async => declined;
  @override
  Future<void> startOutgoing({
    required String callId,
    required String calleeName,
    required bool isVideo,
  }) async {}
  @override
  Future<void> setConnected(String callId) async => log.add('connected');
  @override
  Future<void> endCall(String callId) async => log.add('end $callId');
  @override
  Future<void> endAllCalls() async => log.add('endAll');
}

class _Repo extends Fake implements VideoCallRepository {
  final early = <String>[];
  @override
  set onLocalScreenShareEndedExternally(void Function()? callback) {}
  @override
  void connectEarly(String wsUrl, String token) => early.add('connect $token');
  @override
  void dropEarlyCall() => early.add('drop');
  @override
  bool muteEarlyCall(bool muted) => false;
}

class _History extends Mock implements CallHistoryRepository {}

const _id = '3f2b8f6e-7d11-4c5c-9a5e-0f3b6a1c2d3e';
const _anna = '+966500000001';

/// A phone hears of one call from the socket, from a push and from its own call
/// screen, in any order, and the app may be closed (P17).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _Socket socket;
  late _Phone phone;
  late _Repo repo;
  late List<CallHistoryRecord> history;
  late CallCubit cubit;

  const data = {
    'callId': _id,
    'callerId': _anna,
    'callerName': 'Anna',
    'isVideo': false,
    'ringMs': 45000,
  };
  const tokens = {'livekitToken': 'tok', 'livekitUrl': 'wss://lk'};
  CallInvite invite({bool accepted = false, String id = _id}) => CallInvite(
    callId: id,
    callerId: _anna,
    callerName: 'Anna',
    ringUntil: DateTime.now().add(const Duration(seconds: 40)),
    accepted: accepted,
  );

  setUpAll(() {
    registerFallbackValue(
      const CallHistoryRecord(
        id: '',
        contactUserId: '',
        contactName: '',
        direction: CallDirection.incoming,
        outcome: CallOutcome.missed,
        callType: CallType.voice,
        startedAt: 0,
      ),
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('flutter_ringtone_player'),
          (_) async => null,
        );
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    socket = _Socket();
    phone = _Phone();
    repo = _Repo();
    history = [];
    final historyRepo = _History();
    when(() => historyRepo.add(any())).thenAnswer((i) async {
      history.add(i.positionalArguments.single as CallHistoryRecord);
      return const Right(unit);
    });
    cubit = CallCubit(socket, repo, phone, historyRepo);
  });

  tearDown(() => cubit.close());

  test('socket and push together ring once', () async {
    socket.open();
    socket.onIncomingCall!(data);
    cubit.onCallPush({...data, 'isVideo': 'false', 'ringMs': '44000'});
    phone.events.add(CallKitRinging(_id, invite()));

    expect(cubit.state, isA<CallIncoming>());
    expect(phone.log, ['ring']);
  });

  test('answered before the app ran: connects, then answers', () async {
    phone.shown = [invite(accepted: true)];
    await cubit.syncNativeCalls();

    expect(cubit.state, isA<CallConnecting>());
    expect(socket.connects, greaterThan(0));
    expect(socket.sent, isEmpty);

    socket.open(ringing: data);
    expect(socket.sent, ['accept $_anna']);
    socket.onCallAccepted!(tokens);
    expect((cubit.state as CallActive).contactName, 'Anna');
    // The phone showed it already.
    expect(phone.log, isNot(contains('ring')));
  });

  test('answered too late: the server says that it is over', () async {
    phone.shown = [invite(accepted: true)];
    await cubit.syncNativeCalls();
    socket.open();
    socket.onCallEnded!({'reason': 'caller_canceled'});

    expect(cubit.state, const CallEnded(reason: 'missed'));
    expect(phone.log, contains('endAll'));
    await pumpEventQueue();
    expect(history.single.outcome, CallOutcome.missed);
  });

  test('the caller hung up before this phone was connected', () async {
    cubit.appOnScreen = () => false;
    phone.events.add(CallKitRinging(_id, invite()));
    expect(cubit.state, isA<CallIncoming>());

    socket.open();

    expect(cubit.state, const CallEnded(reason: 'missed'));
    expect(phone.log, containsAll(['endAll', 'missed']));
  });

  test('a call that still rings goes on after a reconnect', () async {
    socket.open();
    socket.onIncomingCall!(data);
    socket.open(ringing: data);
    expect(cubit.state, isA<CallIncoming>());
    expect(phone.log, ['ring']);

    socket.open();
    expect(cubit.state, const CallEnded(reason: 'missed'));
  });

  test('declined without a connection: the server hears it later', () async {
    phone.events.add(CallKitDecline(_id, invite()));
    expect(cubit.state, const CallEnded(reason: 'rejected'));
    expect(socket.sent, isEmpty);
    expect(socket.connects, greaterThan(0));

    socket.open(ringing: data);
    expect(socket.sent, ['reject $_anna']);
    expect(cubit.state, const CallEnded(reason: 'rejected'));
    expect(phone.log, isNot(contains('ring')));
  });

  test('declined while the app was starting (iPhone)', () async {
    phone.declined = [_id];
    await cubit.syncNativeCalls();
    expect(socket.connects, 1);
    socket.open(ringing: data);
    expect(socket.sent, ['reject $_anna']);
    expect(cubit.state, isA<CallIdle>());
  });

  test('a push that comes after the end does not ring', () async {
    socket.open();
    socket.onIncomingCall!(data);
    socket.onCallEnded!({'callId': _id, 'reason': 'caller_canceled'});
    await pumpEventQueue();
    phone.log.clear();

    cubit.onCallPush(data);
    phone.events.add(CallKitRinging(_id, invite()));

    expect(cubit.state, const CallEnded(reason: 'missed'));
    expect(phone.log, ['end $_id']);
  });

  test('the end of another call changes nothing', () async {
    socket.open();
    socket.onIncomingCall!(data);
    cubit.acceptCall();
    socket.onCallAccepted!(tokens);

    socket.onCallEnded!({'callId': 'another', 'reason': 'caller_canceled'});
    phone.events.add(const CallKitEnd('another'));
    phone.events.add(const CallKitTimeout(_id));

    expect(cubit.state, isA<CallActive>());
  });

  test('a repeated answer keeps the call as it is', () async {
    socket.open();
    socket.onIncomingCall!(data);
    cubit.acceptCall();
    socket.onCallAccepted!(tokens);
    socket.onCallAccepted!({'livekitToken': 'other'});
    expect((cubit.state as CallActive).livekitToken, 'tok');
  });

  test('on a locked phone the call connects without its screen', () async {
    cubit.appOnScreen = () => false;
    socket.open();
    socket.onIncomingCall!(data);
    phone.events.add(CallKitAccept(_id, invite()));
    socket.onCallAccepted!(tokens);
    expect(repo.early, ['connect tok']);

    phone.events.add(const CallKitEnd(_id));
    await pumpEventQueue();
    expect(cubit.state, isA<CallIdle>());
    expect(socket.sent.last, 'end');
    expect(repo.early.last, 'drop');
  });

  test('on the screen the call page connects by itself', () async {
    cubit.appOnScreen = () => true;
    socket.open();
    socket.onIncomingCall!(data);
    cubit.acceptCall();
    socket.onCallAccepted!(tokens);
    expect(repo.early, isEmpty);
  });

  test('nobody is logged in: nothing rings', () async {
    socket.loggedIn = false;
    phone.events.add(CallKitRinging(_id, invite()));
    await pumpEventQueue();
    expect(cubit.state, const CallEnded(reason: 'missed'));
    expect(phone.log, contains('endAll'));
  });

  test('what is left of older calls disappears at the start', () async {
    await cubit.syncNativeCalls();
    expect(phone.log, ['endAll']);
    expect(cubit.state, isA<CallIdle>());
  });

  test('an answer without a reply tries again and then gives up', () {
    fakeAsync((async) {
      socket.open();
      socket.onIncomingCall!(data);
      cubit.acceptCall();
      final before = socket.connects;

      async.elapse(const Duration(seconds: 6));
      expect(socket.connects, before + 1);
      socket.open(ringing: data);
      expect(socket.sent, ['accept $_anna', 'accept $_anna']);

      async.elapse(const Duration(seconds: 25));
      expect(cubit.state, const CallEnded(reason: 'call_error'));
    });
  });

  test('stops ringing by itself when the server is silent', () {
    fakeAsync((async) {
      socket.open();
      socket.onIncomingCall!(data);
      async.elapse(const Duration(seconds: 49));
      expect(cubit.state, isA<CallIncoming>());
      async.elapse(const Duration(seconds: 2));
      expect(cubit.state, const CallEnded(reason: 'missed'));
    });
  });

  group('the caller', () {
    void call() {
      socket.open();
      cubit.initiateCall(targetUserId: '+966500000002', targetName: 'Badr');
    }

    test('hears that nobody answered', () async {
      call();
      socket.onCallEnded!({'callId': _id, 'reason': 'no_answer'});
      expect(cubit.state, const CallEnded(reason: 'no_answer'));
    });

    test('does not ring for ever without the server', () {
      fakeAsync((async) {
        call();
        async.elapse(const Duration(seconds: 56));
        expect(cubit.state, const CallEnded(reason: 'no_answer'));
        expect(socket.sent.last, 'end');
      });
    });

    for (final reason in ['target_busy', 'too_many_calls']) {
      test('hears why: $reason', () {
        call();
        socket.onCallError!({'reason': reason});
        expect(cubit.state, CallEnded(reason: reason));
      });
    }

    test('is called at the same moment: the incoming call counts', () async {
      call();
      socket.onIncomingCall!(data);
      expect(cubit.state, isA<CallIncoming>());
      await pumpEventQueue();
      cubit.acceptCall();
      expect(socket.sent.last, 'accept $_anna');
    });
  });
}
