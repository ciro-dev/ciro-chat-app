import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:fpdart/fpdart.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/error/failures.dart';
import '../../../../core/services/push_notification_service.dart';
import '../../domain/repositories/auth_repository.dart';
import '../datasources/auth_remote_data_source.dart';
import '../datasources/auth_local_data_source.dart';

@LazySingleton(as: AuthRepository)
class AuthRepositoryImpl implements AuthRepository {
  final AuthRemoteDataSource _remoteDataSource;
  final AuthLocalDataSource _localDataSource;

  AuthRepositoryImpl(this._remoteDataSource, this._localDataSource);

  @override
  Future<Either<Failure, void>> sendOtp(String phoneNumber) async {
    try {
      await _remoteDataSource.sendOtp(phoneNumber);
      return const Right(null);
    } on DioException catch (e) {
      return Left(ServerFailure.fromDioException(e));
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, Map<String, dynamic>>> verifyOtp(
    String phoneNumber,
    String code,
  ) async {
    try {
      final response = await _remoteDataSource.verifyOtp(phoneNumber, code);

      // Robust extraction: check both root and nested 'data' field
      String? accessToken = response['accessToken'] as String?;
      String? refreshToken = response['refreshToken'] as String?;

      if (accessToken == null && response.containsKey('data')) {
        final data = response['data'] as Map<String, dynamic>?;
        accessToken = data?['accessToken'] as String?;
        refreshToken = data?['refreshToken'] as String?;
      }

      if (accessToken != null && accessToken.isNotEmpty) {
        final user = response['user'] as Map<String, dynamic>?;
        final userId = user?['_id'] ?? user?['id'] ?? '';
        await _localDataSource.saveUserPhone(phoneNumber);
        await _localDataSource.saveUserId(userId);
        await _localDataSource.saveTokens(
          accessToken: accessToken,
          refreshToken: refreshToken ?? '',
        );
        await _localDataSource.setLoggedInStatus(true);
        return Right(response);
      } else {
        return const Left(
          AuthFailure('Invalid token payload. Expected "accessToken"'),
        );
      }
    } on DioException catch (e) {
      return Left(ServerFailure.fromDioException(e));
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

  /// Logout must not wait long on the network.
  static const _serverLogoutTimeout = Duration(seconds: 5);

  @override
  Future<Either<Failure, void>> logout() async {
    try {
      // Before deleteTokens(): the request sends the refresh token.
      await _endServerSession();
      await _localDataSource.deleteTokens();
      return const Right(null);
    } catch (e) {
      return Left(CacheFailure(e.toString()));
    }
  }

  /// Revokes this device's session on the server, which also closes its
  /// sockets. Without it the session and its refresh token stay valid after
  /// logout. Best effort: errors and timeouts are ignored.
  Future<void> _endServerSession() async {
    try {
      final refreshToken = await _localDataSource.getRefreshToken();
      if (refreshToken == null || refreshToken.isEmpty) return;
      await _remoteDataSource
          .logout(
            refreshToken: refreshToken,
            deviceToken: _push?.registeredDeviceToken,
            voipToken: _push?.registeredVoipToken,
          )
          .timeout(_serverLogoutTimeout);
    } catch (e) {
      debugPrint('[AuthRepository] Server logout failed (ignored): $e');
    }
  }

  /// Knows this device's push tokens: the logout teardown has already deleted
  /// the one of FCM by now.
  PushNotificationService? get _push {
    try {
      if (!getIt.isRegistered<PushNotificationService>()) return null;
      return getIt<PushNotificationService>();
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Either<Failure, bool>> checkAuthStatus() async {
    try {
      final token = await _localDataSource.getAccessToken();
      final isLoggedIn = await _localDataSource.getLoggedInStatus();
      final isAuthenticated = token != null && token.isNotEmpty && isLoggedIn;
      return Right(isAuthenticated);
    } catch (e) {
      return Left(CacheFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, void>> sendPhoneChangeOtp(
    String newPhoneNumber,
  ) async {
    try {
      await _remoteDataSource.sendPhoneChangeOtp(newPhoneNumber);
      return const Right(null);
    } on DioException catch (e) {
      return Left(ServerFailure.fromDioException(e));
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }

  @override
  Future<Either<Failure, Map<String, dynamic>>> verifyPhoneChange({
    required String newPhoneNumber,
    required String code,
    String? deviceToken,
    String? voipToken,
  }) async {
    try {
      final response = await _remoteDataSource.verifyPhoneChange(
        newPhoneNumber: newPhoneNumber,
        code: code,
        deviceToken: deviceToken,
        voipToken: voipToken,
      );
      // Tokens first: the stored refresh token died with the change, and a
      // refresh with it would log the user out.
      await _localDataSource.saveTokens(
        accessToken: response['accessToken'] as String,
        refreshToken: response['refreshToken'] as String,
      );
      await _localDataSource.saveUserPhone(newPhoneNumber);
      return Right(response);
    } on DioException catch (e) {
      return Left(ServerFailure.fromDioException(e));
    } catch (e) {
      return Left(ServerFailure(e.toString()));
    }
  }
}
