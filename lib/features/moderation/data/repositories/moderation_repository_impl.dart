import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:fpdart/fpdart.dart';
import 'package:injectable/injectable.dart';
import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/core/network/dio_client.dart';
import 'package:ciro_chat_app/features/moderation/domain/entities/blocked_person.dart';
import 'package:ciro_chat_app/features/moderation/domain/entities/report_reason.dart';
import 'package:ciro_chat_app/features/moderation/domain/entities/report_target.dart';
import 'package:ciro_chat_app/features/moderation/domain/repositories/moderation_repository.dart';

@LazySingleton(as: ModerationRepository)
class ModerationRepositoryImpl implements ModerationRepository {
  ModerationRepositoryImpl(this._client);

  final DioClient _client;

  @override
  Future<Either<Failure, bool>> report(
    ReportTarget target,
    ReportReason reason, {
    String? customReason,
  }) => _guard(() async {
    final response = await _client.dio.post<Map<String, dynamic>>(
      '/reports',
      data: {
        'targetType': target.type,
        'targetId': target.id,
        'reason': reason.code,
        'customReason': ?customReason,
      },
    );
    final data = response.data!['data'] as Map<String, dynamic>;
    return data['alreadyReported'] == true;
  });

  @override
  Future<Either<Failure, List<BlockedPerson>>> blockedPeople() =>
      _guard(() async {
        final response = await _client.dio.get<Map<String, dynamic>>(
          '/chat/blocked-people',
        );
        return [
          for (final person in response.data!['data'] as List<dynamic>)
            BlockedPerson(
              id: person['id'] as String,
              name: person['name'] as String? ?? '',
              ciroId: person['ciroId'] as String? ?? '',
            ),
        ];
      });

  Future<Either<Failure, T>> _guard<T>(Future<T> Function() request) async {
    try {
      return Right(await request());
    } on DioException catch (e) {
      if (e.response?.statusCode == 429)
        return const Left(RateLimitedFailure());
      return Left(ServerFailure.fromDioException(e));
    } catch (e) {
      // An answer that does not look as expected.
      debugPrint('[ModerationRepository] ${e.runtimeType}');
      return Left(ServerFailure(e.toString()));
    }
  }
}
