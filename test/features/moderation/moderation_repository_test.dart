import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/core/network/dio_client.dart';
import 'package:ciro_chat_app/features/moderation/data/repositories/moderation_repository_impl.dart';
import 'package:ciro_chat_app/features/moderation/domain/entities/blocked_person.dart';
import 'package:ciro_chat_app/features/moderation/domain/entities/report_reason.dart';
import 'package:ciro_chat_app/features/moderation/domain/entities/report_target.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class _DioClient extends Mock implements DioClient {}

void main() {
  /// What the app sent, and what the server answers.
  late RequestOptions sent;
  late Response<dynamic> Function(RequestOptions options) answer;
  late ModerationRepositoryImpl repository;

  Response<dynamic> ok(RequestOptions options, Object? data) => Response(
    requestOptions: options,
    statusCode: 200,
    data: <String, dynamic>{'success': true, 'data': data},
  );

  setUp(() {
    final dio = Dio(BaseOptions(baseUrl: 'https://api.example'))
      ..interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            sent = options;
            final response = answer(options);
            response.statusCode == 200
                ? handler.resolve(response)
                : handler.reject(
                    DioException.badResponse(
                      statusCode: response.statusCode!,
                      requestOptions: options,
                      response: response,
                    ),
                  );
          },
        ),
      );
    final client = _DioClient();
    when(() => client.dio).thenReturn(dio);
    repository = ModerationRepositoryImpl(client);
  });

  test('a report says what is wrong with what', () async {
    answer = (options) =>
        ok(options, {'reported': true, 'alreadyReported': false});

    final result = await repository.report(
      const ReportTarget.message('client-id'),
      ReportReason.childSafety,
    );

    expect(sent.method, 'POST');
    expect(sent.path, '/reports');
    expect(sent.data, {
      'targetType': 'message',
      'targetId': 'client-id',
      'reason': 'child_safety',
    });
    expect(result, const Right<Failure, bool>(false));
  });

  test('"other" carries the words of the user', () async {
    answer = (options) =>
        ok(options, {'reported': true, 'alreadyReported': true});

    final result = await repository.report(
      const ReportTarget.user('u1'),
      ReportReason.other,
      customReason: 'Pretends to be my bank',
    );

    expect(sent.data, {
      'targetType': 'user',
      'targetId': 'u1',
      'reason': 'other',
      'customReason': 'Pretends to be my bank',
    });
    expect(result, const Right<Failure, bool>(true));
  });

  test('too many reports are told apart from other failures', () async {
    Future<Object?> failureFor(int status) async {
      answer = (options) =>
          Response(requestOptions: options, statusCode: status);
      final result = await repository.report(
        const ReportTarget.user('u1'),
        ReportReason.spam,
      );
      return result.fold((failure) => failure, (_) => null);
    }

    expect(await failureFor(429), isA<RateLimitedFailure>());
    expect(await failureFor(500), isA<ServerFailure>());
  });

  test('the blocked people come with their names', () async {
    answer = (options) => ok(options, [
      {'id': 'u1', 'name': 'Sara', 'ciroId': 'sara_1'},
      {'id': 'u2'},
    ]);

    final result = await repository.blockedPeople();

    expect(sent.path, '/chat/blocked-people');
    expect(result.getOrElse((_) => []), const [
      BlockedPerson(id: 'u1', name: 'Sara', ciroId: 'sara_1'),
      BlockedPerson(id: 'u2', name: '', ciroId: ''),
    ]);
  });

  test('an unexpected answer is a failure, not a crash', () async {
    answer = (options) => ok(options, 'nonsense');
    expect((await repository.blockedPeople()).isLeft(), isTrue);
  });
}
