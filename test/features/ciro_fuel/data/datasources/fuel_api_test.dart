import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ciro_chat_app/core/network/dio_client.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/datasources/fuel_api.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

class _MockClient extends Mock implements DioClient {}

class _Adapter implements HttpClientAdapter {
  _Adapter(this.respond);

  final ResponseBody Function(RequestOptions options, Stream<Uint8List>? body)
  respond;
  RequestOptions? last;
  List<int> lastBody = const [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    last = options;
    if (requestStream != null) {
      final chunks = <int>[];
      await for (final c in requestStream) {
        chunks.addAll(c);
      }
      lastBody = chunks;
    }
    return respond(options, requestStream);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody json(Object body, {int status = 200}) => ResponseBody.fromString(
  jsonEncode(body),
  status,
  headers: {
    Headers.contentTypeHeader: ['application/json'],
  },
);

void main() {
  late Dio dio;
  late FuelApi api;
  late _Adapter adapter;

  void setUpWith(
    ResponseBody Function(RequestOptions, Stream<Uint8List>?) respond,
  ) {
    adapter = _Adapter(respond);
    dio = Dio(BaseOptions(baseUrl: 'http://test'))..httpClientAdapter = adapter;
    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (o, h) {
          o.headers['Authorization'] = 'Bearer abc';
          h.next(o);
        },
      ),
    );
    final client = _MockClient();
    when(() => client.dio).thenReturn(dio);
    api = FuelApi(client);
  }

  test('unwraps the envelope and gives null for data: null', () async {
    setUpWith(
      (_, _) => json({
        'success': true,
        'message': 'ok',
        'data': {'a': 1},
      }),
    );
    expect(await api.get('/x'), {'a': 1});
    setUpWith((_, _) => json({'success': true, 'message': 'ok', 'data': null}));
    expect(await api.get('/x'), isNull);
  });

  test('nested maps come back as Map<String, dynamic>', () {
    final out =
        FuelApi.unwrap({
              'success': true,
              'data': {
                'a': <dynamic, dynamic>{
                  'b': <dynamic, dynamic>{'c': 1},
                },
                'list': [
                  <dynamic, dynamic>{'x': 2},
                ],
              },
            })
            as Map<String, dynamic>;
    expect(out['a'], isA<Map<String, dynamic>>());
    expect(
      (out['a'] as Map<String, dynamic>)['b'],
      isA<Map<String, dynamic>>(),
    );
    expect(((out['list'] as List).first), isA<Map<String, dynamic>>());
  });

  test('an error envelope becomes a FuelFailure', () async {
    setUpWith(
      (_, _) => json({
        'success': false,
        'error': 'Conflict',
        'message': 'This car already has an active verification session',
        'statusCode': 409,
      }, status: 409),
    );
    await expectLater(
      api.post('/payment-verification', body: {}),
      throwsA(
        isA<FuelFailure>().having((f) => f.code, 'code', FuelErrorCode.carBusy),
      ),
    );
  });

  test('a success=false body with HTTP 200 also throws', () {
    expect(
      () => FuelApi.unwrap({
        'success': false,
        'message': 'Payment verification session expired',
        'statusCode': 410,
      }),
      throwsA(
        isA<FuelFailure>().having(
          (f) => f.code,
          'code',
          FuelErrorCode.sessionExpired,
        ),
      ),
    );
  });

  test('multipart sends the JPEG file part and string fields', () async {
    setUpWith((_, _) => json({'success': true, 'data': {}}));
    final dir = await Directory.systemTemp.createTemp('fuel_api_test');
    final f = File('${dir.path}/x.jpg')
      ..writeAsBytesSync([0xFF, 0xD8, 0xFF, 1, 2, 3]);
    await api.multipart(
      '/payment-verification/1/dashboard-before',
      filePath: f.path,
      filename: 'dashboard-before.jpg',
      fields: {'odometerKm': '152340'},
    );
    final text = latin1.decode(adapter.lastBody);
    expect(text, contains('name="file"'));
    expect(text, contains('filename="dashboard-before.jpg"'));
    expect(text.toLowerCase(), contains('content-type: image/jpeg'));
    expect(text, contains('name="odometerKm"'));
    expect(text, contains('152340'));
    await dir.delete(recursive: true);
  });

  test('the Bearer header from the client is sent', () async {
    setUpWith((_, _) => json({'success': true, 'data': {}}));
    await api.get('/x');
    expect(adapter.last!.headers['Authorization'], 'Bearer abc');
  });

  test('a dropped connection is offline', () async {
    setUpWith(
      (o, _) => throw DioException(
        requestOptions: o,
        type: DioExceptionType.connectionError,
      ),
    );
    await expectLater(
      api.get('/x'),
      throwsA(
        isA<FuelFailure>().having((f) => f.code, 'code', FuelErrorCode.offline),
      ),
    );
  });
}
