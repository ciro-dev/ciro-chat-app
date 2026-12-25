import 'dart:async';
import 'dart:convert';

import 'package:fake_async/fake_async.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:ciro_chat_app/features/auth/presentation/bloc/auth_cubit.dart';
import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/core/di/injection.dart';
import 'package:ciro_chat_app/core/network/socket_service.dart';
import 'package:ciro_chat_app/features/chat/presentation/bloc/chat_cubit.dart';
import 'package:ciro_chat_app/features/video_call/presentation/bloc/call_cubit.dart';
import 'package:ciro_chat_app/features/chat/data/datasources/chat_local_data_source.dart';

import 'package:ciro_chat_app/core/services/notification_action_service.dart';
import 'package:ciro_chat_app/core/services/push_notification_service.dart';
import 'package:ciro_chat_app/core/error/revocation_exception.dart';
import 'package:ciro_chat_app/core/services/token_refresh_service.dart';
import 'package:ciro_chat_app/core/services/watch_session_service.dart';
import 'package:ciro_chat_app/features/call_recording/presentation/bloc/call_recording_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/datasources/fuel_local_data_source.dart';
import 'package:ciro_chat_app/features/family_allowance/data/datasources/allowance_local_data_source.dart';
import 'package:ciro_chat_app/features/family_allowance/data/realtime/allowance_realtime_sync.dart';
import 'package:ciro_chat_app/features/map/presentation/bloc/map_cubit.dart';
import 'package:ciro_chat_app/features/profile/presentation/bloc/profile_cubit.dart';
import 'package:ciro_chat_app/features/reels/presentation/bloc/reels_feed_bloc.dart';
import 'package:ciro_chat_app/features/reels/presentation/bloc/reels_interaction_cubit.dart';

import '../../mocks.dart';

class _MockFuelLocal extends Mock implements FuelLocalDataSource {}

class _MockPush extends Mock implements PushNotificationService {}

class _MockProfileCubit extends Mock implements ProfileCubit {}

class _MockMapCubit extends Mock implements MapCubit {}

class _MockRecordingCubit extends Mock implements CallRecordingCubit {}

class _MockReelsFeedBloc extends Mock implements ReelsFeedBloc {}

class _MockReelsInteractionCubit extends Mock
    implements ReelsInteractionCubit {}

class _MockAllowanceSync extends Mock implements AllowanceRealtimeSync {}

class _MockNotificationActions extends Mock
    implements NotificationActionService {}

class _MockWatchSession extends Mock implements WatchSessionService {}

class _MockAllowanceLocal extends Mock implements AllowanceLocalDataSource {}

class _MockTokenRefresh extends Mock implements TokenRefreshService {}

/// An access token that has already expired.
final _expiredToken = [
  '{}',
  '{"exp":${DateTime.now().millisecondsSinceEpoch ~/ 1000 - 60}}',
  'signature',
].map((part) => base64Url.encode(utf8.encode(part))).join('.');

void main() {
  late AuthCubit cubit;
  late MockAuthRepository mockRepository;
  late MockAuthLocalDataSource mockLocalDataSource;
  late MockSocketService mockSocketService;
  late MockChatCubit mockChatCubit;
  late MockCallCubit mockCallCubit;
  late MockChatLocalDataSource mockChatLocalDataSource;
  late _MockFuelLocal mockFuelLocal;
  late _MockPush mockPush;
  late _MockProfileCubit mockProfileCubit;
  late _MockMapCubit mockMapCubit;
  late _MockWatchSession mockWatchSession;
  late _MockAllowanceLocal mockAllowanceLocal;
  late _MockTokenRefresh mockTokenRefresh;

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
    mockSocketService = MockSocketService();
    mockChatCubit = MockChatCubit();
    mockCallCubit = MockCallCubit();
    mockChatLocalDataSource = MockChatLocalDataSource();

    getIt.registerSingleton<SocketService>(mockSocketService);
    getIt.registerSingleton<ChatCubit>(mockChatCubit);
    getIt.registerSingleton<CallCubit>(mockCallCubit);
    getIt.registerSingleton<ChatLocalDataSource>(mockChatLocalDataSource);

    mockPush = _MockPush();
    mockProfileCubit = _MockProfileCubit();
    mockMapCubit = _MockMapCubit();
    mockWatchSession = _MockWatchSession();
    mockAllowanceLocal = _MockAllowanceLocal();
    final recordingCubit = _MockRecordingCubit();
    when(() => recordingCubit.state).thenReturn(const RecordingIdle());

    mockTokenRefresh = _MockTokenRefresh();

    getIt.registerSingleton<TokenRefreshService>(mockTokenRefresh);
    getIt.registerSingleton<PushNotificationService>(mockPush);
    getIt.registerSingleton<ProfileCubit>(mockProfileCubit);
    getIt.registerSingleton<MapCubit>(mockMapCubit);
    getIt.registerSingleton<WatchSessionService>(mockWatchSession);
    getIt.registerSingleton<AllowanceLocalDataSource>(mockAllowanceLocal);
    getIt.registerSingleton<CallRecordingCubit>(recordingCubit);
    getIt.registerSingleton<ReelsFeedBloc>(_MockReelsFeedBloc());
    getIt.registerSingleton<ReelsInteractionCubit>(
      _MockReelsInteractionCubit(),
    );
    getIt.registerSingleton<AllowanceRealtimeSync>(_MockAllowanceSync());
    final notificationActions = _MockNotificationActions();
    when(() => notificationActions.start()).thenAnswer((_) async {});
    getIt.registerSingleton<NotificationActionService>(notificationActions);
  });

  setUp(() {
    mockRepository = MockAuthRepository();
    mockLocalDataSource = MockAuthLocalDataSource();
    mockFuelLocal = _MockFuelLocal();
    cubit = AuthCubit(mockRepository, mockLocalDataSource, mockFuelLocal);

    // Reset interactions on singletons registered in getIt
    clearInteractions(mockSocketService);
    clearInteractions(mockChatCubit);
    clearInteractions(mockCallCubit);
    clearInteractions(mockChatLocalDataSource);
    clearInteractions(mockPush);
    clearInteractions(mockProfileCubit);
    clearInteractions(mockMapCubit);
    clearInteractions(mockWatchSession);
    clearInteractions(mockAllowanceLocal);
    clearInteractions(mockTokenRefresh);

    // Default setups
    when(() => mockSocketService.connect(any())).thenReturn(null);
    when(() => mockSocketService.disconnect()).thenReturn(null);
    when(
      () => mockChatCubit.silentSyncContacts(),
    ).thenAnswer((_) async => true);
    when(() => mockChatCubit.reset()).thenReturn(null);
    when(() => mockCallCubit.reset()).thenAnswer((_) async {});
    when(
      () => mockChatLocalDataSource.clearAllData(),
    ).thenAnswer((_) async => {});
    when(() => mockPush.init()).thenAnswer((_) async {});
    when(() => mockPush.dispose()).thenAnswer((_) async {});
    when(() => mockProfileCubit.load()).thenAnswer((_) async {});
    when(() => mockMapCubit.refreshSession()).thenAnswer((_) async {});
    when(() => mockMapCubit.reset()).thenAnswer((_) async {});
    when(() => mockWatchSession.revokeAndClear()).thenAnswer((_) async {});
    when(() => mockAllowanceLocal.clearAll()).thenAnswer((_) async {});
    when(() => mockFuelLocal.clearAll()).thenAnswer((_) async {});
  });

  tearDown(() {
    cubit.close();
  });

  group('verifyAuthStatus', () {
    test(
      'should emit [AuthLoading, Authenticated] when repository returns true',
      () async {
        // arrange
        when(
          () => mockRepository.checkAuthStatus(),
        ).thenAnswer((_) async => const Right(true));
        when(
          () => mockLocalDataSource.getAccessToken(),
        ).thenAnswer((_) async => 'token');

        // assert later
        final expected = [const AuthLoading(), const Authenticated()];
        expectLater(cubit.stream, emitsInOrder(expected));

        // act
        await cubit.verifyAuthStatus();

        verify(() => mockSocketService.connect('token')).called(1);
      },
    );

    test(
      'should emit [AuthLoading, Unauthenticated] when repository returns false',
      () async {
        // arrange
        when(
          () => mockRepository.checkAuthStatus(),
        ).thenAnswer((_) async => const Right(false));

        // assert later
        final expected = [const AuthLoading(), const Unauthenticated()];
        expectLater(cubit.stream, emitsInOrder(expected));

        // act
        await cubit.verifyAuthStatus();

        verify(() => mockSocketService.disconnect()).called(1);
      },
    );
  });

  // P18: without internet the refresh never ends.
  group('verifyAuthStatus with an expired token', () {
    late Completer<String> refresh;
    late String storedToken;

    setUp(() {
      storedToken = _expiredToken;
      when(
        () => mockRepository.checkAuthStatus(),
      ).thenAnswer((_) async => const Right(true));
      when(
        () => mockRepository.logout(),
      ).thenAnswer((_) async => const Right(null));
      when(
        () => mockLocalDataSource.getAccessToken(),
      ).thenAnswer((_) async => storedToken);
      when(
        () => mockTokenRefresh.refreshTokens(),
      ).thenAnswer((_) => refresh.future);
    });

    /// What the service does when the server gives new tokens.
    void succeed() {
      storedToken = 'fresh';
      refresh.complete('fresh');
    }

    /// Starts the app and waits [seconds]; the answer is the start's result.
    bool? start(FakeAsync async, {required int seconds}) {
      // Made here, so that it belongs to the test's clock.
      refresh = Completer<String>();
      bool? isAuth;
      cubit.verifyAuthStatus().then((value) => isAuth = value);
      async.elapse(Duration(seconds: seconds));
      return isAuth;
    }

    test('waits for the new token while that is quick', () {
      fakeAsync((async) {
        Timer(const Duration(seconds: 2), succeed);

        expect(start(async, seconds: 1), isNull);
        verifyNever(() => mockSocketService.connect(any()));

        async.elapse(const Duration(seconds: 1));
        expect(cubit.state, const Authenticated());
        verify(() => mockSocketService.connect('fresh')).called(1);

        async.elapse(const Duration(seconds: 10));
        verifyNever(() => mockSocketService.connect(any()));
        verify(() => mockPush.init()).called(1);
      });
    });

    test('goes on after 5 seconds, and connects when the token comes', () {
      fakeAsync((async) {
        expect(start(async, seconds: 4), isNull);
        async.elapse(const Duration(seconds: 1));
        expect(cubit.state, const Authenticated());

        async.elapse(const Duration(minutes: 3));
        verifyNever(() => mockSocketService.connect(any()));
        verifyNever(() => mockPush.init());

        succeed();
        async.flushMicrotasks();
        verify(() => mockSocketService.connect('fresh')).called(1);
        verify(() => mockPush.init()).called(1);
        verify(() => mockTokenRefresh.refreshTokens()).called(1);
        expect(cubit.state, const Authenticated());
      });
    });

    test('opens no socket when the token comes in the background', () {
      fakeAsync((async) {
        expect(start(async, seconds: 5), isTrue);
        final binding = TestWidgetsFlutterBinding.instance;
        binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
        addTearDown(binding.resetInternalState);

        succeed();
        async.flushMicrotasks();

        verifyNever(() => mockSocketService.connect(any()));
        verify(() => mockPush.init()).called(1);
      });
    });

    test('a login that the server ended logs out before the home page', () {
      fakeAsync((async) {
        Timer(
          const Duration(seconds: 1),
          () => refresh.completeError(const RevocationException()),
        );

        expect(start(async, seconds: 1), isFalse);
        expect(cubit.state, const Unauthenticated());
        verify(() => mockRepository.logout()).called(1);
        verifyNever(() => mockSocketService.connect(any()));
      });
    });

    test('a login that the server ended logs out later too', () {
      fakeAsync((async) {
        expect(start(async, seconds: 5), isTrue);

        refresh.completeError(const RevocationException());
        async.flushMicrotasks();

        expect(cubit.state, const Unauthenticated());
        verify(() => mockRepository.logout()).called(1);
        verifyNever(() => mockSocketService.connect(any()));
      });
    });

    test('does nothing more when the user signed out meanwhile', () {
      fakeAsync((async) {
        expect(start(async, seconds: 5), isTrue);
        cubit.logOut();
        async.flushMicrotasks();

        succeed();
        async.flushMicrotasks();

        expect(cubit.state, const Unauthenticated());
        verifyNever(() => mockSocketService.connect(any()));
        verifyNever(() => mockPush.init());
      });
    });
  });

  group('submitPhoneNumber', () {
    const tPhone = '1234567890';

    blocTest<AuthCubit, AuthState>(
      'emits [AuthLoading, Unauthenticated] when success',
      build: () {
        when(
          () => mockRepository.sendOtp(any()),
        ).thenAnswer((_) async => const Right(null));
        return cubit;
      },
      act: (cubit) => cubit.submitPhoneNumber(tPhone),
      expect: () => [const AuthLoading(), const Unauthenticated()],
    );

    blocTest<AuthCubit, AuthState>(
      'emits [AuthLoading, AuthError] when failure',
      build: () {
        when(
          () => mockRepository.sendOtp(any()),
        ).thenAnswer((_) async => Left(ServerFailure('Error')));
        return cubit;
      },
      act: (cubit) => cubit.submitPhoneNumber(tPhone),
      expect: () => [const AuthLoading(), AuthError(ServerFailure('Error'))],
    );
  });

  group('submitOtp', () {
    const tPhone = '1234567890';
    const tCode = '1234';
    final tResponse = {'user': 'u123'};

    blocTest<AuthCubit, AuthState>(
      'emits [AuthLoading, Authenticated] when success',
      build: () {
        when(
          () => mockRepository.verifyOtp(any(), any()),
        ).thenAnswer((_) async => Right(tResponse));
        when(
          () => mockLocalDataSource.getAccessToken(),
        ).thenAnswer((_) async => 'token');
        return cubit;
      },
      act: (cubit) => cubit.submitOtp(tPhone, tCode),
      expect: () => [const AuthLoading(), Authenticated(userData: tResponse)],
    );
  });

  group('logOut', () {
    test(
      'should perform all teardown steps and emit Unauthenticated',
      () async {
        // arrange
        when(
          () => mockRepository.logout(),
        ).thenAnswer((_) async => const Right(null));

        // assert later
        final expected = [const AuthLoading(), const Unauthenticated()];
        expectLater(cubit.stream, emitsInOrder(expected));

        // act
        await cubit.logOut();

        // assert
        verify(() => mockChatCubit.reset()).called(1);
        verify(() => mockCallCubit.reset()).called(1);
        verify(() => mockSocketService.disconnect()).called(1);
        verify(() => mockPush.dispose()).called(1);
        verify(() => mockWatchSession.revokeAndClear()).called(1);
        verify(() => mockChatLocalDataSource.clearAllData()).called(1);
        verify(() => mockAllowanceLocal.clearAll()).called(1);
        verify(() => mockFuelLocal.clearAll()).called(1);
        verify(() => mockRepository.logout()).called(1);
      },
    );
  });
}
