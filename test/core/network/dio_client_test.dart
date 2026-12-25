import 'dart:typed_data';

import 'package:ciro_chat_app/core/di/injection.dart';
import 'package:ciro_chat_app/core/network/dio_client.dart';
import 'package:ciro_chat_app/core/network/socket_service.dart';
import 'package:ciro_chat_app/core/services/token_refresh_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../features/auth/mocks.dart';

class _MockTokenRefresh extends Mock implements TokenRefreshService {}

class _MockSocket extends Mock implements SocketService {}

/// Answers every request itself and keeps what would have left the phone.
class _FakeServer implements HttpClientAdapter {
  final List<(Uri, Object?)> requests = [];
  int Function(Uri uri, Object? authorization) status = (_, _) => 200;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final authorization = options.headers['Authorization'];
    requests.add((options.uri, authorization));
    return ResponseBody.fromString(
      '{}',
      status(options.uri, authorization),
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  late _FakeServer server;
  late _MockTokenRefresh refresh;
  late Dio dio;

  setUp(() {
    dotenv.loadFromString(envString: 'API_URL=https://api.example.com');
    var saved = 'old-token';
    final authLocal = MockAuthLocalDataSource();
    when(() => authLocal.getAccessToken()).thenAnswer((_) async => saved);
    refresh = _MockTokenRefresh();
    when(
      () => refresh.refreshTokens(),
    ).thenAnswer((_) async => saved = 'new-token');
    final socket = _MockSocket();
    when(() => socket.reconnectIfDropped(any())).thenReturn(false);
    getIt
      ..registerSingleton<TokenRefreshService>(refresh)
      ..registerSingleton<SocketService>(socket);

    server = _FakeServer();
    dio = DioClient(authLocal, Dio()).dio..httpClientAdapter = server;
  });
  tearDown(getIt.reset);

  test('sends the login token to our own server', () async {
    await dio.get<dynamic>('/chat/rooms');
    await dio.get<dynamic>('https://api.example.com/uploads/a.jpg');

    expect(server.requests.map((r) => r.$2), [
      'Bearer old-token',
      'Bearer old-token',
    ]);
  });

  test('never sends it to another website', () async {
    await dio.get<dynamic>('https://evil.example.org/a.jpg');
    await dio.get<dynamic>('http://api.example.com/a.jpg');

    expect(server.requests.map((r) => r.$2), [null, null]);
  });

  test('refreshes and asks again when our server answers 401', () async {
    server.status = (_, authorization) =>
        authorization == 'Bearer new-token' ? 200 : 401;

    final response = await dio.get<dynamic>('/chat/rooms');

    expect(response.statusCode, 200);
    expect(server.requests.map((r) => r.$2), [
      'Bearer old-token',
      'Bearer new-token',
    ]);
  });

  test('a 401 from another website brings it no token', () async {
    server.status = (_, _) => 401;

    await expectLater(
      dio.get<dynamic>('https://evil.example.org/a.jpg'),
      throwsA(isA<DioException>()),
    );

    expect(server.requests.map((r) => r.$2), [null]);
    verifyNever(() => refresh.refreshTokens());
  });
}
