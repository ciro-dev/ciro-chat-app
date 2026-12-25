import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/network/dio_client.dart';

abstract class AuthRemoteDataSource {
  Future<void> sendOtp(String phoneNumber);
  Future<Map<String, dynamic>> verifyOtp(String phoneNumber, String code);

  /// Ends this device's session on the server: revokes [refreshToken], closes
  /// the session's sockets and drops the push registration of [deviceToken] and
  /// [voipToken].
  Future<void> logout({
    required String refreshToken,
    String? deviceToken,
    String? voipToken,
  });

  /// Sends a code to [newPhoneNumber], the number the signed-in user wants to
  /// move the account to.
  Future<void> sendPhoneChangeOtp(String newPhoneNumber);

  /// Moves the account to [newPhoneNumber]. Returns the same shape as
  /// [verifyOtp]: the old tokens stop working. The server keeps only the push
  /// registration of [deviceToken] and [voipToken].
  Future<Map<String, dynamic>> verifyPhoneChange({
    required String newPhoneNumber,
    required String code,
    String? deviceToken,
    String? voipToken,
  });
}

@LazySingleton(as: AuthRemoteDataSource)
class AuthRemoteDataSourceImpl implements AuthRemoteDataSource {
  final DioClient _dioClient;

  AuthRemoteDataSourceImpl(this._dioClient);

  /// For requests of somebody who is not signed in. A wrong code answers 401,
  /// and there is no session to refresh: trying it would start a logout.
  static Options get _signedOut =>
      Options(extra: {DioClient.skipRefreshKey: true});

  @override
  Future<void> sendOtp(String phoneNumber) async {
    await _dioClient.dio.post(
      '/auth/send-otp',
      data: {'phoneNumber': phoneNumber},
      options: _signedOut,
    );
  }

  @override
  Future<Map<String, dynamic>> verifyOtp(
    String phoneNumber,
    String code,
  ) async {
    final response = await _dioClient.dio.post(
      '/auth/verify-otp',
      data: {'phoneNumber': phoneNumber, 'code': code},
      options: _signedOut,
    );
    return response.data['data'] as Map<String, dynamic>;
  }

  @override
  Future<void> logout({
    required String refreshToken,
    String? deviceToken,
    String? voipToken,
  }) async {
    await _dioClient.dio.post(
      '/auth/logout',
      data: {
        'refreshToken': refreshToken,
        if (deviceToken != null && deviceToken.isNotEmpty)
          'deviceToken': deviceToken,
        if (voipToken != null && voipToken.isNotEmpty) 'voipToken': voipToken,
      },
      // No refresh on a 401: it would rotate the refresh token sent above,
      // and a revoked session would start a second logout.
      options: Options(extra: {DioClient.skipRefreshKey: true}),
    );
  }

  @override
  Future<void> sendPhoneChangeOtp(String newPhoneNumber) async {
    await _dioClient.dio.post(
      '/auth/change-phone/send-otp',
      data: {'newPhoneNumber': newPhoneNumber},
    );
  }

  @override
  Future<Map<String, dynamic>> verifyPhoneChange({
    required String newPhoneNumber,
    required String code,
    String? deviceToken,
    String? voipToken,
  }) async {
    final response = await _dioClient.dio.post(
      '/auth/change-phone/verify',
      data: {
        'newPhoneNumber': newPhoneNumber,
        'code': code,
        if (deviceToken != null && deviceToken.isNotEmpty)
          'deviceToken': deviceToken,
        if (voipToken != null && voipToken.isNotEmpty) 'voipToken': voipToken,
      },
    );
    return Map<String, dynamic>.from(response.data['data'] as Map);
  }
}
