import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/network/dio_client.dart';

/// The profile endpoints. Each method returns the response's `data` object.
abstract class ProfileRemoteDataSource {
  Future<Map<String, dynamic>> getMe();
  Future<Map<String, dynamic>> updateMe(Map<String, dynamic> changes);
  Future<Map<String, dynamic>> changeCiroId(String ciroId);
  Future<Map<String, dynamic>> uploadAvatar(String filePath);
  Future<Map<String, dynamic>> findByProfileLink(String ciroId, String code);
  Future<Map<String, dynamic>> getPrivacy();
  Future<Map<String, dynamic>> updatePrivacy(Map<String, dynamic> changes);
  Future<Map<String, dynamic>> getNotificationSettings();
  Future<Map<String, dynamic>> updateNotificationSettings(
    Map<String, dynamic> changes,
  );
}

@LazySingleton(as: ProfileRemoteDataSource)
class ProfileRemoteDataSourceImpl implements ProfileRemoteDataSource {
  ProfileRemoteDataSourceImpl(this._dioClient);

  final DioClient _dioClient;

  Dio get _dio => _dioClient.dio;

  @override
  Future<Map<String, dynamic>> getMe() => _data(_dio.get('/users/me'));

  @override
  Future<Map<String, dynamic>> updateMe(Map<String, dynamic> changes) =>
      _data(_dio.put('/users/me', data: changes));

  @override
  Future<Map<String, dynamic>> changeCiroId(String ciroId) =>
      _data(_dio.put('/users/me/ciro-id', data: {'ciroId': ciroId}));

  @override
  Future<Map<String, dynamic>> uploadAvatar(String filePath) async {
    final form = FormData.fromMap({
      'file': await MultipartFile.fromFile(
        filePath,
        contentType: DioMediaType('image', imageSubtypeOf(filePath)),
      ),
    });
    return _data(
      _dio.post(
        '/users/me/avatar',
        data: form,
        options: Options(contentType: 'multipart/form-data'),
      ),
    );
  }

  @override
  Future<Map<String, dynamic>> findByProfileLink(String ciroId, String code) =>
      _data(
        _dio.get(
          '/users/ciro-id/${Uri.encodeComponent(ciroId)}'
          '/${Uri.encodeComponent(code)}',
        ),
      );

  @override
  Future<Map<String, dynamic>> getPrivacy() =>
      _data(_dio.get('/users/me/privacy'));

  @override
  Future<Map<String, dynamic>> updatePrivacy(Map<String, dynamic> changes) =>
      _data(_dio.put('/users/me/privacy', data: changes));

  @override
  Future<Map<String, dynamic>> getNotificationSettings() =>
      _data(_dio.get('/users/me/notification-settings'));

  @override
  Future<Map<String, dynamic>> updateNotificationSettings(
    Map<String, dynamic> changes,
  ) => _data(_dio.put('/users/me/notification-settings', data: changes));

  Future<Map<String, dynamic>> _data(Future<Response<dynamic>> request) async {
    final body = (await request).data;
    final data = body is Map ? body['data'] : null;
    if (data is! Map) throw const FormatException('Response without data');
    return Map<String, dynamic>.from(data);
  }
}

/// The image content subtype for [path], from its extension. The server
/// rejects a file sent without an image content type. An unknown extension
/// counts as JPEG, the format `image_picker` re-encodes to.
String imageSubtypeOf(String path) {
  final extension = path.split('.').last.toLowerCase();
  return switch (extension) {
    'png' || 'webp' || 'heic' || 'heif' => extension,
    _ => 'jpeg',
  };
}
