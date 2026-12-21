import 'package:ciro_chat_app/core/utils/auth_token_cache.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:injectable/injectable.dart';

abstract class AuthLocalDataSource {
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  });
  Future<String?> getAccessToken();
  Future<String?> getRefreshToken();
  Future<void> deleteTokens();
  Future<void> saveUserPhone(String phone);
  Future<String?> getUserPhone();
  Future<void> setLoggedInStatus(bool status);
  Future<bool> getLoggedInStatus();
  Future<void> saveUserId(String userId);
  Future<String?> getUserId();
}

@LazySingleton(as: AuthLocalDataSource)
class AuthLocalDataSourceImpl implements AuthLocalDataSource {
  final FlutterSecureStorage _storage;

  AuthLocalDataSourceImpl(this._storage);

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    await _storage.write(key: 'accessToken', value: accessToken);
    // You might also want to save a refreshToken if your backend generates one
    await _storage.write(key: 'refreshToken', value: refreshToken);
    AuthTokenCache.set(accessToken);
  }

  @override
  Future<String?> getAccessToken() async {
    final token = await _storage.read(key: 'accessToken');
    AuthTokenCache.set(token);
    return token;
  }

  @override
  Future<String?> getRefreshToken() async {
    return await _storage.read(key: 'refreshToken');
  }

  @override
  Future<void> deleteTokens() async {
    await _storage.delete(key: 'accessToken');
    await _storage.delete(key: 'refreshToken');
    await _storage.delete(key: 'userPhone');
    await _storage.delete(key: 'userId');
    await _storage.delete(key: 'isLoggedIn');
    AuthTokenCache.set(null);
  }

  @override
  Future<void> saveUserPhone(String phone) async {
    await _storage.write(key: 'userPhone', value: phone);
  }

  @override
  Future<String?> getUserPhone() async {
    return await _storage.read(key: 'userPhone');
  }

  @override
  Future<void> setLoggedInStatus(bool status) async {
    await _storage.write(key: 'isLoggedIn', value: status.toString());
  }

  @override
  Future<bool> getLoggedInStatus() async {
    final status = await _storage.read(key: 'isLoggedIn');
    return status == 'true';
  }

  @override
  Future<void> saveUserId(String userId) async {
    await _storage.write(key: 'userId', value: userId);
  }

  @override
  Future<String?> getUserId() async {
    return await _storage.read(key: 'userId');
  }
}
