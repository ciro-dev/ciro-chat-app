import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

import '../../../../core/network/dio_client.dart';

/// `flutter_cache_manager` file service on [DioClient], so evidence images
/// carry the JWT and get the 401 refresh (research R19).
class DioFileService extends FileService {
  DioFileService(this._client);

  final DioClient _client;

  @override
  Future<FileServiceResponse> get(
    String url, {
    Map<String, String>? headers,
  }) async {
    final response = await _client.dio.get<ResponseBody>(
      url,
      options: Options(
        responseType: ResponseType.stream,
        headers: headers,
        validateStatus: (_) => true,
      ),
    );
    return _DioResponse(response);
  }
}

class _DioResponse implements FileServiceResponse {
  _DioResponse(this._response);

  final Response<ResponseBody> _response;
  final DateTime _received = DateTime.now();

  @override
  Stream<List<int>> get content => _response.data!.stream;

  @override
  int? get contentLength =>
      int.tryParse(_response.headers.value(Headers.contentLengthHeader) ?? '');

  @override
  int get statusCode => _response.statusCode ?? 0;

  @override
  DateTime get validTill => _received.add(const Duration(days: 1));

  @override
  String? get eTag => _response.headers.value('etag');

  @override
  String get fileExtension {
    final type = _response.headers.value('content-type') ?? '';
    if (type.contains('png')) return '.png';
    if (type.contains('webp')) return '.webp';
    return '.jpg';
  }
}
