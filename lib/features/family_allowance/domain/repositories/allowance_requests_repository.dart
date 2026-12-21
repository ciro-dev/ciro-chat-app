import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:fpdart/fpdart.dart';

import '../entities/allowance_request.dart';
import '../entities/money.dart';
import '../entities/request_outcome.dart';

/// Requests for more money (FR-050–057). Writes are online-only: no queue and
/// no optimistic update (constitution III, FR-073).
abstract class AllowanceRequestsRepository {
  /// Parent side: pending requests of all children, newest first.
  Stream<List<AllowanceRequest>> watchPendingRequests();

  /// Child side: the signed-in child's own requests, newest first.
  Stream<List<AllowanceRequest>> watchMyRequests();

  /// Child: send one request. A `REQUEST_ALREADY_PENDING` failure carries the
  /// pending request in `ServerFailure.data`, and it is also cached.
  Future<Either<Failure, AllowanceRequest>> create(
    Money amount,
    RequestReason reason,
    RequestSource source,
  );

  Future<Either<Failure, RequestPage>> refreshMine({String? cursor});

  /// Child: cancel own pending request.
  Future<Either<Failure, AllowanceRequest>> cancel(String requestId);

  /// Parent: loads one list into the cache. `pending` also replaces cached
  /// pending rows that the server no longer lists as pending.
  Future<Either<Failure, RequestPage>> refreshForParent({
    required bool pending,
    String? cursor,
  });

  /// Parent: full amount = the request amount; partial is 0 < x < amount.
  Future<Either<Failure, ApproveResult>> approve(
    String requestId,
    Money amount, {
    String? note,
  });

  Future<Either<Failure, AllowanceRequest>> decline(
    String requestId, {
    String? note,
  });

  /// A cached request by id, or null.
  Future<AllowanceRequest?> getCachedRequest(String requestId);
}
