import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:fpdart/fpdart.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/network/dio_client.dart';
import '../../domain/entities/account_deletion_info.dart';
import '../../domain/repositories/account_deletion_repository.dart';

@LazySingleton(as: AccountDeletionRepository)
class AccountDeletionRepositoryImpl implements AccountDeletionRepository {
  AccountDeletionRepositoryImpl(this._client);

  final DioClient _client;

  static const _path = '/users/me/deletion';

  @override
  Future<Either<Failure, AccountDeletionInfo>> info() => _guard(() async {
    final response = await _client.dio.get<Map<String, dynamic>>(_path);
    final data = response.data!['data'] as Map<String, dynamic>;
    final willLose = data['willLose'] as Map<String, dynamic>?;
    final seconds = (willLose?['translationSeconds'] as num?) ?? 0;
    return AccountDeletionInfo(
      blockers: [
        for (final code in data['blockers'] as List<dynamic>)
          DeletionBlocker.fromCode(code as String),
      ],
      translationMinutes: seconds ~/ 60,
    );
  });

  @override
  Future<Either<Failure, void>> sendCode() =>
      _guard(() => _client.dio.post<void>('$_path/send-otp'));

  @override
  Future<Either<Failure, void>> confirm(String code) => _guard(
    () => _client.dio.post<void>('$_path/confirm', data: {'code': code}),
  );

  Future<Either<Failure, T>> _guard<T>(Future<T> Function() request) async {
    try {
      return Right(await request());
    } on DioException catch (e) {
      return Left(ServerFailure.fromDioException(e));
    } catch (e) {
      debugPrint('[AccountDeletionRepository] ${e.runtimeType}');
      // The code keeps it apart from a connection problem, which has none.
      return Left(ServerFailure(e.toString(), code: 'UNREADABLE_RESPONSE'));
    }
  }
}
