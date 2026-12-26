import 'dart:io';
import 'dart:typed_data';

import 'package:ciro_chat_app/core/network/dio_client.dart';
import 'package:ciro_chat_app/features/reels/data/datasources/reels_remote_datasource.dart';
import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../auth/mocks.dart';

class _FakeServer implements HttpClientAdapter {
  late RequestOptions request;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    request = options;
    return ResponseBody.fromString(
      '{"data":{"id":"r1"}}',
      201,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  test('a slow connection has ten minutes to send a reel', () async {
    dotenv.loadFromString(envString: 'API_URL=https://api.example.com');
    final authLocal = MockAuthLocalDataSource();
    when(() => authLocal.getAccessToken()).thenAnswer((_) async => 'token');
    final server = _FakeServer();
    final client = DioClient(authLocal, Dio());
    client.dio.httpClientAdapter = server;

    final folder = await Directory.systemTemp.createTemp('reel-upload');
    addTearDown(() => folder.delete(recursive: true));
    final video = File('${folder.path}/clip.mp4')..writeAsBytesSync([1, 2, 3]);

    final reel = await ReelsRemoteDataSourceImpl(client).uploadReel(
      videoPath: video.path,
      description: '',
      uploadKey: '7c9e6679-7425-40de-944b-e07fc1f90ae7',
    );

    expect(reel.id, 'r1');
    expect(server.request.sendTimeout, const Duration(minutes: 10));
    expect(server.request.receiveTimeout, const Duration(minutes: 5));
    expect(
      server.request.headers['Idempotency-Key'],
      '7c9e6679-7425-40de-944b-e07fc1f90ae7',
    );
    // Multipart, and not the JSON type of the other requests.
    expect(server.request.contentType, startsWith('multipart/form-data'));
  });
}
