import 'package:ciro_chat_app/core/network/dio_client.dart';
import 'package:ciro_chat_app/features/chat/data/datasources/chat_remote_data_source.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../auth/mocks.dart';

class _MockDioClient extends Mock implements DioClient {}

void main() {
  late MockDio dio;
  late ChatRemoteDataSourceImpl dataSource;
  late List<List<String>> sentBatches;

  setUp(() {
    dio = MockDio();
    final dioClient = _MockDioClient();
    when(() => dioClient.dio).thenReturn(dio);
    dataSource = ChatRemoteDataSourceImpl(dioClient, MockAuthLocalDataSource());

    sentBatches = [];
    when(
      () => dio.post<dynamic>(
        '/chat/messages/sync-statuses',
        data: any(named: 'data'),
      ),
    ).thenAnswer((invocation) async {
      final body = invocation.namedArguments[#data] as Map<String, dynamic>;
      final ids = (body['clientMessageIds'] as List).cast<String>();
      sentBatches.add(ids);
      return Response<dynamic>(
        requestOptions: RequestOptions(path: '/chat/messages/sync-statuses'),
        data: {
          'data': [
            for (final id in ids) {'clientMessageId': id, 'status': 'read'},
          ],
        },
      );
    });
  });

  test('sends at most 500 ids per request and merges the results', () async {
    final ids = [for (var i = 0; i < 1201; i++) 'm$i'];

    final result = await dataSource.syncMessageStatuses(ids);

    expect(sentBatches.map((b) => b.length), [500, 500, 201]);
    expect(sentBatches.expand((b) => b), ids);
    final statuses = result.getOrElse((_) => {});
    expect(statuses.length, 1201);
    expect(statuses['m1200'], 'read');
  });

  test('sends one request for a small list', () async {
    await dataSource.syncMessageStatuses(['a', 'b']);

    expect(sentBatches, [
      ['a', 'b'],
    ]);
  });

  test('sends nothing for an empty list', () async {
    final result = await dataSource.syncMessageStatuses([]);

    expect(sentBatches, isEmpty);
    expect(result.getOrElse((_) => {'x': 'y'}), isEmpty);
  });
}
