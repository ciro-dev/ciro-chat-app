import 'package:fpdart/fpdart.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/error/failures.dart';
import '../../domain/entities/allowance_request.dart';
import '../../domain/entities/money.dart';
import '../../domain/entities/request_outcome.dart';
import '../../domain/repositories/allowance_requests_repository.dart';
import '../datasources/allowance_api.dart';
import '../datasources/allowance_local_data_source.dart';
import '../datasources/allowance_remote_data_source.dart';
import '../datasources/allowance_requests_remote_data_source.dart';
import '../models/request_models.dart';
import 'allowance_guard.dart';

@LazySingleton(as: AllowanceRequestsRepository)
class AllowanceRequestsRepositoryImpl implements AllowanceRequestsRepository {
  AllowanceRequestsRepositoryImpl(
    this._remote,
    this._allowanceRemote,
    this._local,
  );

  final AllowanceRequestsRemoteDataSource _remote;
  final AllowanceRemoteDataSource _allowanceRemote;
  final AllowanceLocalDataSource _local;

  static const _tag = 'RequestsRepo';

  @override
  Stream<List<AllowanceRequest>> watchPendingRequests() =>
      _local.watchPendingRequests();

  @override
  Stream<List<AllowanceRequest>> watchMyRequests() => _local.watchMyRequests();

  @override
  Future<AllowanceRequest?> getCachedRequest(String requestId) =>
      _local.getRequest(requestId);

  @override
  Future<Either<Failure, AllowanceRequest>> create(
    Money amount,
    RequestReason reason,
    RequestSource source,
  ) => _guardKeepingConflict('pending', () async {
    final request = await _remote.create(amount, reason, source);
    await _local.upsertRequests([request]);
    return request;
  });

  @override
  Future<Either<Failure, RequestPage>> refreshMine({String? cursor}) =>
      guardAllowance(_tag, () async {
        final page = await _remote.listMine(cursor: cursor);
        await _local.upsertRequests(page.items);
        return page;
      });

  @override
  Future<Either<Failure, AllowanceRequest>> cancel(String requestId) =>
      _guardKeepingConflict('request', () async {
        final request = await _remote.cancel(requestId);
        await _local.upsertRequests([request]);
        return request;
      });

  @override
  Future<Either<Failure, RequestPage>> refreshForParent({
    required bool pending,
    String? cursor,
  }) => guardAllowance(_tag, () async {
    final page = await _remote.listForParent(pending: pending, cursor: cursor);
    await _local.upsertRequests(page.items);
    // A complete first page tells us which cached "pending" rows are stale.
    if (pending && cursor == null && page.nextCursor == null) {
      await _local.pruneMissingPending(page.items.map((r) => r.id).toSet());
    }
    return page;
  });

  @override
  Future<Either<Failure, ApproveResult>> approve(
    String requestId,
    Money amount, {
    String? note,
  }) => _guardKeepingConflict('request', () async {
    final result = await _remote.approve(requestId, amount, note: note);
    await _local.upsertRequests([result.request]);
    await _local.upsertChildSummary(result.summary);
    await _refreshWalletQuietly();
    return result;
  });

  @override
  Future<Either<Failure, AllowanceRequest>> decline(
    String requestId, {
    String? note,
  }) => _guardKeepingConflict('request', () async {
    final request = await _remote.decline(requestId, note: note);
    await _local.upsertRequests([request]);
    await _refreshSummaryQuietly(request.childId);
    return request;
  });

  /// Runs [action]; on a 409 that carries the current request in `data[key]`,
  /// caches that request first so every screen shows the real state.
  Future<Either<Failure, T>> _guardKeepingConflict<T>(
    String key,
    Future<T> Function() action,
  ) => guardAllowance(_tag, () async {
    try {
      return await action();
    } on AllowanceApiException catch (e) {
      final current = requestFromFailureData(e.failure.data, key);
      if (current != null) await _local.upsertRequests([current]);
      rethrow;
    }
  });

  Future<void> _refreshWalletQuietly() async {
    try {
      await _local.upsertParentWallet(await _allowanceRemote.getMyWallet());
    } on AllowanceApiException {
      // The next wallet refresh picks it up.
    }
  }

  Future<void> _refreshSummaryQuietly(String childId) async {
    try {
      await _local.upsertChildSummary(
        await _allowanceRemote.getChildSummary(childId),
      );
    } on AllowanceApiException {
      // The allowanceUpdated / requestResolved events bring it anyway.
    }
  }
}
