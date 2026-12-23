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

class _Repo extends Mock implements AuthRepository {}

class _Local extends Mock implements AuthLocalDataSource {}

class _Recording extends Mock implements CallRecordingCubit {}

class _Chat extends Mock implements ChatCubit {}

class _Call extends Mock implements CallCubit {}

class _Map extends Mock implements MapCubit {}

class _Profile extends Mock implements ProfileCubit {}

class _Feed extends Mock implements ReelsFeedBloc {}

class _Interaction extends Mock implements ReelsInteractionCubit {}

class _Sync extends Mock implements AllowanceRealtimeSync {}

class _Actions extends Mock implements NotificationActionService {}

class _Socket extends Mock implements SocketService {}

class _Push extends Mock implements PushNotificationService {}

class _Watch extends Mock implements WatchSessionService {}

class _ChatLocal extends Mock implements ChatLocalDataSource {}

class _AllowanceLocal extends Mock implements AllowanceLocalDataSource {}

class _FuelLocal extends Mock implements FuelLocalDataSource {}

/// Constitution 1.6.0, V-A step 8: the Ciro Fuel cache is cleared right after
/// the allowance cache and before the tokens are deleted.
void main() {
  late _Repo repo;
  late _AllowanceLocal allowanceLocal;
  late _FuelLocal fuelLocal;
  late AuthCubit cubit;

  void register<T extends Object>(T mock) {
    if (getIt.isRegistered<T>()) getIt.unregister<T>();
    getIt.registerSingleton<T>(mock);
  }

  setUp(() {
    repo = _Repo();
    allowanceLocal = _AllowanceLocal();
    fuelLocal = _FuelLocal();

    final recording = _Recording();
    when(() => recording.state).thenReturn(const RecordingIdle());
    register<CallRecordingCubit>(recording);
    final chat = _Chat();
    when(chat.reset).thenReturn(null);
    register<ChatCubit>(chat);
    final call = _Call();
    when(call.reset).thenAnswer((_) async {});
    register<CallCubit>(call);
    final profile = _Profile();
    when(profile.reset).thenReturn(null);
    register<ProfileCubit>(profile);
    final map = _Map();
    when(map.reset).thenAnswer((_) async {});
    register<MapCubit>(map);
    final feed = _Feed();
    when(feed.resetForLogout).thenReturn(null);
    register<ReelsFeedBloc>(feed);
    final interaction = _Interaction();
    when(interaction.reset).thenReturn(null);
    register<ReelsInteractionCubit>(interaction);
    final sync = _Sync();
    when(sync.stop).thenReturn(null);
    register<AllowanceRealtimeSync>(sync);
    final actions = _Actions();
    when(actions.stop).thenReturn(null);
    register<NotificationActionService>(actions);
    final socket = _Socket();
    when(socket.disconnect).thenReturn(null);
    register<SocketService>(socket);
    final push = _Push();
    when(push.dispose).thenAnswer((_) async {});
    register<PushNotificationService>(push);
    final watch = _Watch();
    when(watch.revokeAndClear).thenAnswer((_) async {});
    register<WatchSessionService>(watch);
    final chatLocal = _ChatLocal();
    when(chatLocal.clearAllData).thenAnswer((_) async {});
    register<ChatLocalDataSource>(chatLocal);
    when(allowanceLocal.clearAll).thenAnswer((_) async {});
    register<AllowanceLocalDataSource>(allowanceLocal);
    when(fuelLocal.clearAll).thenAnswer((_) async {});
    when(() => repo.logout()).thenAnswer((_) async => const Right(null));

    cubit = AuthCubit(repo, _Local(), fuelLocal);
  });

  tearDown(() => cubit.close());

  test('logOut clears allowance, then fuel, then deletes the tokens', () async {
    await cubit.logOut();

    verifyInOrder([allowanceLocal.clearAll, fuelLocal.clearAll, repo.logout]);
    expect(cubit.state, isA<Unauthenticated>());
  });
}
