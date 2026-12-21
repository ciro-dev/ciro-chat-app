import 'package:flutter/foundation.dart';
import 'package:fpdart/fpdart.dart';
import 'package:sqflite/sqflite.dart';

import '../../../../core/error/failures.dart';
import '../datasources/allowance_api.dart';

/// Maps data-layer exceptions to domain failures (constitution VII).
Future<Either<Failure, T>> guardAllowance<T>(
  String tag,
  Future<T> Function() action,
) async {
  try {
    return Right(await action());
  } on AllowanceApiException catch (e) {
    debugPrint(
      '[$tag] api failure code=${e.failure.code} status=${e.failure.statusCode}',
    );
    return Left(e.failure);
  } on DatabaseException catch (e) {
    debugPrint('[$tag] cache failure: $e');
    return Left(CacheFailure(e.toString()));
  } catch (e) {
    debugPrint('[$tag] unexpected failure: $e');
    return Left(ServerFailure(e.toString()));
  }
}
