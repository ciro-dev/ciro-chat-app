import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:fpdart/fpdart.dart';
import 'package:ciro_chat_app/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:ciro_chat_app/core/error/failures.dart';

import '../../mocks.dart';

void main() {
  late AuthRepositoryImpl repository;
  late MockAuthRemoteDataSource mockRemoteDataSource;
  late MockAuthLocalDataSource mockLocalDataSource;

  setUp(() {
    mockRemoteDataSource = MockAuthRemoteDataSource();
    mockLocalDataSource = MockAuthLocalDataSource();
    repository = AuthRepositoryImpl(mockRemoteDataSource, mockLocalDataSource);
  });

  group('sendOtp', () {
    const tPhone = '1234567890';

    test('should return Right(null) when remote call is successful', () async {
      // arrange
      when(
        () => mockRemoteDataSource.sendOtp(any()),
      ).thenAnswer((_) async => {});

      // act
      final result = await repository.sendOtp(tPhone);

      // assert
      expect(result, equals(const Right(null)));
      verify(() => mockRemoteDataSource.sendOtp(tPhone)).called(1);
    });

    test('should return Left(ServerFailure) when remote call fails', () async {
      // arrange
      when(
        () => mockRemoteDataSource.sendOtp(any()),
      ).thenThrow(Exception('Server Error'));

      // act
      final result = await repository.sendOtp(tPhone);

      // assert
      expect(result, isA<Left<Failure, void>>());
      final failure = result.fold((l) => l, (r) => null);
      expect(failure, isA<ServerFailure>());
    });

    test('keeps why the server refused, so the page can say it', () async {
      final request = RequestOptions(path: '/auth/send-otp');
      when(() => mockRemoteDataSource.sendOtp(any())).thenThrow(
        DioException.badResponse(
          statusCode: 400,
          requestOptions: request,
          response: Response(
            requestOptions: request,
            statusCode: 400,
            data: {
              'success': false,
              'error': 'SMS_COUNTRY_NOT_SUPPORTED',
              'message': 'Codes are not sent to phone numbers of this country',
            },
          ),
        ),
      );

      final result = await repository.sendOtp(tPhone);

      final failure = result.fold((l) => l, (r) => null) as ServerFailure;
      expect(
        (failure.statusCode, failure.code),
        (400, 'SMS_COUNTRY_NOT_SUPPORTED'),
      );
    });
  });

  group('verifyOtp', () {
    const tPhone = '1234567890';
    const tCode = '1234';
    final tResponse = {
      'accessToken': 'at',
      'refreshToken': 'rt',
      'user': {'_id': 'u123'},
    };

    test(
      'should save tokens and return Right(response) when verification is successful',
      () async {
        // arrange
        when(
          () => mockRemoteDataSource.verifyOtp(any(), any()),
        ).thenAnswer((_) async => tResponse);
        when(
          () => mockLocalDataSource.saveUserPhone(any()),
        ).thenAnswer((_) async => {});
        when(
          () => mockLocalDataSource.saveUserId(any()),
        ).thenAnswer((_) async => {});
        when(
          () => mockLocalDataSource.saveTokens(
            accessToken: any(named: 'accessToken'),
            refreshToken: any(named: 'refreshToken'),
          ),
        ).thenAnswer((_) async => {});
        when(
          () => mockLocalDataSource.setLoggedInStatus(any()),
        ).thenAnswer((_) async => {});

        // act
        final result = await repository.verifyOtp(tPhone, tCode);

        // assert
        expect(result, equals(Right(tResponse)));
        verify(() => mockRemoteDataSource.verifyOtp(tPhone, tCode)).called(1);
        verify(
          () => mockLocalDataSource.saveTokens(
            accessToken: 'at',
            refreshToken: 'rt',
          ),
        ).called(1);
        verify(() => mockLocalDataSource.setLoggedInStatus(true)).called(1);
      },
    );

    test(
      'should return Left(AuthFailure) when response is missing accessToken',
      () async {
        // arrange
        when(
          () => mockRemoteDataSource.verifyOtp(any(), any()),
        ).thenAnswer((_) async => {});

        // act
        final result = await repository.verifyOtp(tPhone, tCode);

        // assert
        expect(result, isA<Left<Failure, Map<String, dynamic>>>());
        final failure = result.fold((l) => l, (r) => null);
        expect(failure, isA<AuthFailure>());
      },
    );

    test('should return Left(ServerFailure) when remote call fails', () async {
      // arrange
      when(
        () => mockRemoteDataSource.verifyOtp(any(), any()),
      ).thenThrow(Exception('Verify Error'));

      // act
      final result = await repository.verifyOtp(tPhone, tCode);

      // assert
      expect(result, isA<Left<Failure, Map<String, dynamic>>>());
    });

    test('a refused code keeps its status, not the raw exception', () async {
      Future<ServerFailure> refusedWith(int status, String message) async {
        final request = RequestOptions(path: '/auth/verify-otp');
        when(() => mockRemoteDataSource.verifyOtp(any(), any())).thenThrow(
          DioException.badResponse(
            statusCode: status,
            requestOptions: request,
            response: Response<dynamic>(
              requestOptions: request,
              statusCode: status,
              data: {'success': false, 'message': message},
            ),
          ),
        );
        final result = await repository.verifyOtp(tPhone, tCode);
        return result.fold((l) => l, (r) => null)! as ServerFailure;
      }

      expect((await refusedWith(429, 'Too many attempts.')).statusCode, 429);
      final wrongCode = await refusedWith(401, 'Invalid or expired OTP');
      expect(wrongCode.statusCode, 401);
      expect(wrongCode.message, 'Invalid or expired OTP');
    });
  });

  group('checkAuthStatus', () {
    test('should return Right(true) when token exists and logged in', () async {
      // arrange
      when(
        () => mockLocalDataSource.getAccessToken(),
      ).thenAnswer((_) async => 'at');
      when(
        () => mockLocalDataSource.getLoggedInStatus(),
      ).thenAnswer((_) async => true);

      // act
      final result = await repository.checkAuthStatus();

      // assert
      expect(result, equals(const Right(true)));
    });

    test('should return Right(false) when token is missing', () async {
      // arrange
      when(
        () => mockLocalDataSource.getAccessToken(),
      ).thenAnswer((_) async => null);
      when(
        () => mockLocalDataSource.getLoggedInStatus(),
      ).thenAnswer((_) async => true);

      // act
      final result = await repository.checkAuthStatus();

      // assert
      expect(result, equals(const Right(false)));
    });
  });

  group('logout', () {
    void stubRemoteLogout(Future<void> Function() answer) {
      when(
        () => mockRemoteDataSource.logout(
          refreshToken: any(named: 'refreshToken'),
          deviceToken: any(named: 'deviceToken'),
        ),
      ).thenAnswer((_) => answer());
    }

    setUp(() {
      when(
        () => mockLocalDataSource.getRefreshToken(),
      ).thenAnswer((_) async => 'refresh-1');
      when(() => mockLocalDataSource.deleteTokens()).thenAnswer((_) async {});
    });

    test('ends the server session before deleting the tokens', () async {
      stubRemoteLogout(() async {});

      final result = await repository.logout();

      expect(result, equals(const Right(null)));
      verifyInOrder([
        () => mockRemoteDataSource.logout(
          refreshToken: 'refresh-1',
          deviceToken: any(named: 'deviceToken'),
        ),
        () => mockLocalDataSource.deleteTokens(),
      ]);
    });

    test('still deletes the tokens when the server call fails', () async {
      stubRemoteLogout(() async => throw Exception('offline'));

      final result = await repository.logout();

      expect(result, equals(const Right(null)));
      verify(() => mockLocalDataSource.deleteTokens()).called(1);
    });

    test('skips the server call when there is no refresh token', () async {
      when(
        () => mockLocalDataSource.getRefreshToken(),
      ).thenAnswer((_) async => null);

      await repository.logout();

      verifyNever(
        () => mockRemoteDataSource.logout(
          refreshToken: any(named: 'refreshToken'),
          deviceToken: any(named: 'deviceToken'),
        ),
      );
      verify(() => mockLocalDataSource.deleteTokens()).called(1);
    });
  });

  group('verifyPhoneChange', () {
    const newPhone = '+201012345678';
    const response = {
      'accessToken': 'at-2',
      'refreshToken': 'rt-2',
      'user': {'_id': 'u123'},
    };

    test('stores the new tokens, then the new number', () async {
      when(
        () => mockRemoteDataSource.verifyPhoneChange(
          newPhoneNumber: newPhone,
          code: '123456',
          deviceToken: 'push-1',
        ),
      ).thenAnswer((_) async => response);
      when(
        () => mockLocalDataSource.saveTokens(
          accessToken: any(named: 'accessToken'),
          refreshToken: any(named: 'refreshToken'),
        ),
      ).thenAnswer((_) async {});
      when(
        () => mockLocalDataSource.saveUserPhone(any()),
      ).thenAnswer((_) async {});

      final result = await repository.verifyPhoneChange(
        newPhoneNumber: newPhone,
        code: '123456',
        deviceToken: 'push-1',
      );

      expect(result.getOrElse((_) => const {}), response);
      verifyInOrder([
        () => mockLocalDataSource.saveTokens(
          accessToken: 'at-2',
          refreshToken: 'rt-2',
        ),
        () => mockLocalDataSource.saveUserPhone(newPhone),
      ]);
    });

    test('changes nothing on the device when the server refuses', () async {
      when(
        () => mockRemoteDataSource.verifyPhoneChange(
          newPhoneNumber: any(named: 'newPhoneNumber'),
          code: any(named: 'code'),
          deviceToken: any(named: 'deviceToken'),
        ),
      ).thenThrow(Exception('refused'));

      final result = await repository.verifyPhoneChange(
        newPhoneNumber: newPhone,
        code: '000000',
      );

      expect(result.isLeft(), isTrue);
      verifyZeroInteractions(mockLocalDataSource);
    });
  });
}
