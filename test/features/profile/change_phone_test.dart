import 'package:ciro_chat_app/core/di/injection.dart';
import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/core/network/socket_service.dart';
import 'package:ciro_chat_app/core/services/push_notification_service.dart';
import 'package:ciro_chat_app/features/auth/data/datasources/auth_local_data_source.dart';
import 'package:ciro_chat_app/features/auth/domain/repositories/auth_repository.dart';
import 'package:ciro_chat_app/features/auth/presentation/bloc/auth_cubit.dart';
import 'package:ciro_chat_app/features/chat/presentation/bloc/chat_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/datasources/fuel_local_data_source.dart';
import 'package:ciro_chat_app/features/profile/presentation/bloc/change_phone_cubit.dart';
import 'package:ciro_chat_app/features/profile/presentation/bloc/profile_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class _Repository extends Mock implements AuthRepository {}

class _Auth extends Mock implements AuthCubit {}

class _Push extends Mock implements PushNotificationService {}

class _Local extends Mock implements AuthLocalDataSource {}

class _FuelLocal extends Mock implements FuelLocalDataSource {}

class _Socket extends Mock implements SocketService {}

class _Chat extends Mock implements ChatCubit {}

class _Profile extends Mock implements ProfileCubit {}

const _phone = '+201012345678';
const _response = <String, dynamic>{'accessToken': 'at-2'};

void main() {
  group('ChangePhoneCubit', () {
    late _Repository repository;
    late _Auth auth;
    late _Push push;
    late ChangePhoneCubit cubit;

    setUp(() {
      repository = _Repository();
      auth = _Auth();
      push = _Push();
      cubit = ChangePhoneCubit(repository, auth, push);
      when(() => push.registeredDeviceToken).thenReturn('push-1');
      when(
        () => auth.onPhoneChanged(
          any(),
          pushTokenKept: any(named: 'pushTokenKept'),
        ),
      ).thenAnswer((_) async {});
    });
    tearDown(() => cubit.close());

    When<Future<Either<Failure, Map<String, dynamic>>>> whenVerify() => when(
      () => repository.verifyPhoneChange(
        newPhoneNumber: any(named: 'newPhoneNumber'),
        code: any(named: 'code'),
        deviceToken: any(named: 'deviceToken'),
      ),
    );

    ServerFailure server(int status, [String message = 'x']) =>
        ServerFailure(message, statusCode: status);

    test('names every refusal of send-otp', () async {
      final expected = {
        server(400, 'This is already your phone number'):
            ChangePhoneError.sameNumber,
        server(400, 'bad'): ChangePhoneError.unknown,
        server(409): ChangePhoneError.numberInUse,
        server(429): ChangePhoneError.tooManyAttempts,
        server(503): ChangePhoneError.smsFailed,
        server(500): ChangePhoneError.unknown,
        const ServerFailure('timeout'): ChangePhoneError.offline,
      };
      for (final MapEntry(key: failure, value: error) in expected.entries) {
        when(
          () => repository.sendPhoneChangeOtp(_phone),
        ).thenAnswer((_) async => Left(failure));
        await cubit.sendCode(_phone);
        expect(cubit.state.error, error, reason: '$failure');
      }
    });

    test('names every refusal of verify and keeps the session', () async {
      final expected = {
        server(400, 'Invalid or expired OTP'): ChangePhoneError.invalidCode,
        server(409): ChangePhoneError.numberInUse,
        server(429): ChangePhoneError.tooManyAttempts,
        const ServerFailure('timeout'): ChangePhoneError.offline,
      };
      for (final MapEntry(key: failure, value: error) in expected.entries) {
        whenVerify().thenAnswer((_) async => Left(failure));
        await cubit.verify(_phone, '000000');
        expect(cubit.state.error, error, reason: '$failure');
      }
      verifyNever(
        () => auth.onPhoneChanged(
          any(),
          pushTokenKept: any(named: 'pushTokenKept'),
        ),
      );
    });

    test('a second tap while the code is checked does nothing', () async {
      whenVerify().thenAnswer((_) async => const Right(_response));
      await Future.wait([
        cubit.verify(_phone, '123456'),
        cubit.verify(_phone, '123456'),
      ]);
      verify(
        () => repository.verifyPhoneChange(
          newPhoneNumber: _phone,
          code: '123456',
          deviceToken: 'push-1',
        ),
      ).called(1);
      verify(
        () => auth.onPhoneChanged(_response, pushTokenKept: true),
      ).called(1);
      expect(cubit.state.status, ChangePhoneStatus.changed);
    });

    test('says when no push token was sent', () async {
      when(() => push.registeredDeviceToken).thenReturn(null);
      whenVerify().thenAnswer((_) async => const Right(_response));
      await cubit.verify(_phone, '123456');
      verify(
        () => auth.onPhoneChanged(_response, pushTokenKept: false),
      ).called(1);
    });
  });

  group('AuthCubit.onPhoneChanged', () {
    late _Socket socket;
    late _Push push;
    late _Chat chat;
    late _Profile profile;
    late AuthCubit cubit;

    void register<T extends Object>(T mock) {
      if (getIt.isRegistered<T>()) getIt.unregister<T>();
      getIt.registerSingleton<T>(mock);
      addTearDown(() => getIt.unregister<T>());
    }

    setUp(() {
      socket = _Socket();
      push = _Push();
      chat = _Chat();
      profile = _Profile();
      register<SocketService>(socket);
      register<PushNotificationService>(push);
      register<ChatCubit>(chat);
      register<ProfileCubit>(profile);
      when(socket.disconnect).thenReturn(null);
      when(() => socket.connect(any())).thenAnswer((_) {});
      when(push.reregisterToken).thenAnswer((_) async {});
      when(chat.refreshCurrentUser).thenAnswer((_) async {});
      when(profile.load).thenAnswer((_) async {});
      final local = _Local();
      when(local.getAccessToken).thenAnswer((_) async => 'at-2');
      cubit = AuthCubit(_Repository(), local, _FuelLocal());
      addTearDown(cubit.close);
    });

    test('reconnects with the new token before the app reloads', () async {
      await cubit.onPhoneChanged(_response, pushTokenKept: true);

      verifyInOrder([
        socket.disconnect,
        () => socket.connect('at-2'),
        chat.refreshCurrentUser,
        profile.load,
      ]);
      verifyNever(push.reregisterToken);
      expect(cubit.state, isA<Authenticated>());
    });

    test(
      'registers for push again when the server deleted the token',
      () async {
        await cubit.onPhoneChanged(_response, pushTokenKept: false);
        verify(push.reregisterToken).called(1);
      },
    );
  });
}
