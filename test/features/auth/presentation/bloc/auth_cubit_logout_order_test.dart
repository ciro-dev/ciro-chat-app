import 'package:ciro_chat_app/core/di/injection.dart';
import 'package:ciro_chat_app/core/network/socket_service.dart';
import 'package:ciro_chat_app/core/services/notification_action_service.dart';
import 'package:ciro_chat_app/core/services/push_notification_service.dart';
import 'package:ciro_chat_app/core/services/watch_session_service.dart';
import 'package:ciro_chat_app/features/auth/data/datasources/auth_local_data_source.dart';
import 'package:ciro_chat_app/features/auth/domain/repositories/auth_repository.dart';
import 'package:ciro_chat_app/features/auth/presentation/bloc/auth_cubit.dart';
import 'package:ciro_chat_app/features/call_recording/presentation/bloc/call_recording_cubit.dart';
import 'package:ciro_chat_app/features/chat/data/datasources/chat_local_data_source.dart';
import 'package:ciro_chat_app/features/chat/presentation/bloc/chat_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/datasources/fuel_local_data_source.dart';
import 'package:ciro_chat_app/features/family_allowance/data/datasources/allowance_local_data_source.dart';
import 'package:ciro_chat_app/features/family_allowance/data/realtime/allowance_realtime_sync.dart';
import 'package:ciro_chat_app/features/map/presentation/bloc/map_cubit.dart';
import 'package:ciro_chat_app/features/profile/presentation/bloc/profile_cubit.dart';
import 'package:ciro_chat_app/features/reels/presentation/bloc/reels_feed_bloc.dart';
import 'package:ciro_chat_app/features/reels/presentation/bloc/reels_interaction_cubit.dart';
import 'package:ciro_chat_app/features/video_call/presentation/bloc/call_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class MockRepo extends Mock implements AuthRepository {}

class MockLocal extends Mock implements AuthLocalDataSource {}

class MockRecording extends Mock implements CallRecordingCubit {}

class MockChat extends Mock implements ChatCubit {}

class MockCall extends Mock implements CallCubit {}

class MockMap extends Mock implements MapCubit {}

class MockProfile extends Mock implements ProfileCubit {}

class MockReelsFeed extends Mock implements ReelsFeedBloc {}

class MockReelsInteraction extends Mock implements ReelsInteractionCubit {}

class MockSync extends Mock implements AllowanceRealtimeSync {}

class MockActions extends Mock implements NotificationActionService {}

class MockSocket extends Mock implements SocketService {}

class MockPush extends Mock implements PushNotificationService {}

class MockWatch extends Mock implements WatchSessionService {}

class MockChatLocal extends Mock implements ChatLocalDataSource {}

class MockAllowanceLocal extends Mock implements AllowanceLocalDataSource {}

class MockFuelLocal extends Mock implements FuelLocalDataSource {}

/// 026 (constitution 1.4.0, V-A): the logout teardown order, step by step.
/// The wider auth_cubit_test.dart fails for reasons that predate this feature
/// (its getIt registrations are incomplete), so this test registers exactly
/// the singletons `logOut` touches and records the order they are called in.
void main() {
  final log = <String>[];
  late MockRepo repo;
  late AuthCubit cubit;

  T register<T extends Object>(T mock) {
    if (getIt.isRegistered<T>()) getIt.unregister<T>();
    getIt.registerSingleton<T>(mock);
    return mock;
  }

  late MockWatch watch;
  late MockPush push;
  late MockChatLocal chatLocal;
  late MockAllowanceLocal allowanceLocal;
  late MockSocket socket;
  late MockSync sync;
  late MockActions actions;
  late MockFuelLocal fuelLocal;

  setUp(() {
    log.clear();
    repo = MockRepo();
    fuelLocal = MockFuelLocal();
    when(
      () => fuelLocal.clearAll(),
    ).thenAnswer((_) async => log.add('7b FuelLocalDataSource.clearAll'));
    cubit = AuthCubit(repo, MockLocal(), fuelLocal);

    final recording = register<CallRecordingCubit>(MockRecording());
    when(
      () => (recording as MockRecording).state,
    ).thenReturn(const RecordingIdle());
    final chat = register<ChatCubit>(MockChat()) as MockChat;
    when(() => chat.reset()).thenAnswer((_) => log.add('1 ChatCubit.reset'));
    final call = register<CallCubit>(MockCall()) as MockCall;
    when(
      () => call.reset(),
    ).thenAnswer((_) async => log.add('2 CallCubit.reset'));
    final profile = register<ProfileCubit>(MockProfile()) as MockProfile;
    when(
      () => profile.reset(),
    ).thenAnswer((_) => log.add('2a ProfileCubit.reset'));
    final map = register<MapCubit>(MockMap()) as MockMap;
    when(() => map.reset()).thenAnswer((_) async {});
    final feed = register<ReelsFeedBloc>(MockReelsFeed()) as MockReelsFeed;
    when(() => feed.resetForLogout()).thenAnswer((_) {});
    final interaction =
        register<ReelsInteractionCubit>(MockReelsInteraction())
            as MockReelsInteraction;
    when(() => interaction.reset()).thenAnswer((_) {});

    sync = register<AllowanceRealtimeSync>(MockSync()) as MockSync;
    when(
      () => sync.stop(),
    ).thenAnswer((_) => log.add('2b AllowanceRealtimeSync.stop'));
    actions = register<NotificationActionService>(MockActions()) as MockActions;
    when(
      () => actions.stop(),
    ).thenAnswer((_) => log.add('2c NotificationActionService.stop'));
    socket = register<SocketService>(MockSocket()) as MockSocket;
    when(
      () => socket.disconnect(),
    ).thenAnswer((_) => log.add('3 SocketService.disconnect'));
    push = register<PushNotificationService>(MockPush()) as MockPush;
    when(
      () => push.dispose(),
    ).thenAnswer((_) async => log.add('4 PushNotificationService.dispose'));
    watch = register<WatchSessionService>(MockWatch()) as MockWatch;
    when(
      () => watch.revokeAndClear(),
    ).thenAnswer((_) async => log.add('5 WatchSessionService.revokeAndClear'));
    chatLocal = register<ChatLocalDataSource>(MockChatLocal()) as MockChatLocal;
    when(
      () => chatLocal.clearAllData(),
    ).thenAnswer((_) async => log.add('6 ChatLocalDataSource.clearAllData'));
    allowanceLocal =
        register<AllowanceLocalDataSource>(MockAllowanceLocal())
            as MockAllowanceLocal;
    when(
      () => allowanceLocal.clearAll(),
    ).thenAnswer((_) async => log.add('7 AllowanceLocalDataSource.clearAll'));

    when(() => repo.logout()).thenAnswer((_) async {
      log.add('8 AuthLocalDataSource.deleteTokens');
      return const Right(null);
    });
  });

  tearDown(() async {
    await cubit.close();
  });

  int at(String step) => log.indexWhere((e) => e.startsWith(step));

  test(
    'the allowance and watch steps sit exactly where constitution V-A (1.4.0) puts them',
    () async {
      await cubit.logOut();

      expect(cubit.state, isA<Unauthenticated>());
      // 3 → 4 → 5 → 6 → 7 → 8, with the new steps 5 and 7 in their places.
      final order = ['3 ', '4 ', '5 ', '6 ', '7 ', '8 '].map(at).toList();
      expect(
        order,
        everyElement(isNonNegative),
        reason: 'every step ran: $log',
      );
      expect([...order]..sort(), order, reason: 'in the mandated order: $log');
      expect(at('1 '), lessThan(at('3 ')));
      expect(at('2 '), lessThan(at('3 ')));
    },
  );

  test(
    'calls at the same moment share one logout, a later one runs again',
    () async {
      await Future.wait([cubit.logOut(), cubit.logOut()]);
      verify(() => repo.logout()).called(1);

      await cubit.logOut();
      verify(() => repo.logout()).called(1);
    },
  );

  test(
    'WatchSessionService.revokeAndClear runs after PushNotificationService.dispose and before any local data is wiped',
    () async {
      await cubit.logOut();
      expect(at('5 '), greaterThan(at('4 ')));
      expect(at('5 '), lessThan(at('6 ')));
      expect(at('5 '), lessThan(at('7 ')));
      // It needs the access token, so it must also run before the credentials go.
      expect(at('5 '), lessThan(at('8 ')));
    },
  );

  test(
    'AllowanceLocalDataSource.clearAll runs right after ChatLocalDataSource.clearAllData and before the credentials are deleted',
    () async {
      await cubit.logOut();
      expect(at('7 '), equals(at('6 ') + 1));
      expect(at('7 '), lessThan(at('8 ')));
    },
  );

  test(
    'the realtime listeners and notification-action service are stopped before the socket disconnects',
    () async {
      await cubit.logOut();
      expect(at('2a '), inInclusiveRange(0, at('3 ')));
      expect(at('2b '), lessThan(at('3 ')));
      expect(at('2c '), lessThan(at('3 ')));
    },
  );

  test(
    'even if the watch step throws, the data wipe and credential deletion still run',
    () async {
      when(
        () => watch.revokeAndClear(),
      ).thenThrow(StateError('bridge exploded'));
      await cubit.logOut();
      expect(cubit.state, isA<Unauthenticated>());
      expect(
        at('6 '),
        isNonNegative,
        reason: 'chat data must still be wiped: $log',
      );
      expect(
        at('7 '),
        isNonNegative,
        reason: 'allowance data must still be wiped: $log',
      );
      expect(
        at('8 '),
        isNonNegative,
        reason: 'credentials must still be deleted: $log',
      );
    },
  );
}
