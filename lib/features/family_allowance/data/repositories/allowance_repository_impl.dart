import 'package:fpdart/fpdart.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/error/failures.dart';
import '../../domain/entities/activity_item.dart';
import '../../domain/entities/activity_page.dart';
import '../../domain/entities/allowance_settings.dart';
import '../../domain/entities/child_summary.dart';
import '../../domain/entities/family_role.dart';
import '../../domain/entities/money.dart';
import '../../domain/entities/money_move.dart';
import '../../domain/repositories/allowance_repository.dart';
import '../datasources/allowance_api.dart';
import '../datasources/allowance_local_data_source.dart';
import '../datasources/allowance_remote_data_source.dart';
import '../models/allowance_settings_model.dart';
import 'allowance_guard.dart';

@LazySingleton(as: AllowanceRepository)
class AllowanceRepositoryImpl implements AllowanceRepository {
  AllowanceRepositoryImpl(this._remote, this._local);

  final AllowanceRemoteDataSource _remote;
  final AllowanceLocalDataSource _local;

  static const _tag = 'AllowanceRepo';

  @override
  Stream<ChildSummary?> watchChildSummary(String childId) =>
      _local.watchChildSummary(childId);

  @override
  Stream<ChildSelf?> watchChildSelf() => _local.watchChildSelf();

  @override
  Stream<AllowanceSettings?> watchSettings(String childId) =>
      _local.watchSettings(childId);

  @override
  Future<Either<Failure, ChildSummary>> refreshChildSummary(String childId) =>
      guardAllowance(_tag, () async {
        final summary = await _remote.getChildSummary(childId);
        await _local.upsertChildSummary(summary);
        return summary;
      });

  @override
  Future<Either<Failure, ChildSummary>> refreshMySummary() =>
      guardAllowance(_tag, () async {
        final summary = await _remote.getMySummary();
        await _local.upsertChildSelfSummary(summary);
        return summary;
      });

  @override
  Future<Either<Failure, AllowanceSettings>> refreshChildSettings(
    String childId,
  ) => guardAllowance(_tag, () async {
    final settings = await _remote.getChildSettings(childId);
    await _local.upsertSettings(settings);
    return settings;
  });

  @override
  Future<Either<Failure, AllowanceSettings>> refreshMySettings() =>
      guardAllowance(_tag, () async {
        final settings = await _remote.getMySettings();
        await _local.upsertChildSelfSettings(settings);
        return settings;
      });

  @override
  Future<Either<Failure, AllowanceSettings>> updateSettings(
    AllowanceSettings settings,
  ) => guardAllowance(_tag, () async {
    final saved = await _remote.updateSettings(
      AllowanceSettingsModel.fromEntity(settings),
    );
    await _local.upsertSettings(saved);
    return saved;
  });

  // ── US4 / US7: the activity list ────────────────────────────────────────

  @override
  Stream<List<ActivityItem>> watchTransactions(String childId, {int? limit}) =>
      _local.watchTransactions(childId, limit: limit);

  @override
  Future<Either<Failure, ActivityPage>> fetchMyTransactions({String? cursor}) =>
      guardAllowance(_tag, () async {
        final childId =
            (await _local.getChildSelf())?.childUserId ??
            (await _remote.getMySummary()).childId;
        final page = await _remote.getMyTransactions(
          childId: childId,
          cursor: cursor,
        );
        await _local.upsertTransactions(page.items);
        return page;
      });

  @override
  Future<Either<Failure, ActivityPage>> fetchChildTransactions(
    String childId, {
    String? cursor,
  }) => guardAllowance(_tag, () async {
    final page = await _remote.getChildTransactions(childId, cursor: cursor);
    await _local.upsertTransactions(page.items);
    return page;
  });

  // ── US6 ─────────────────────────────────────────────────────────────────

  @override
  Stream<ParentWallet?> watchParentWallet() => _local.watchParentWallet();

  @override
  Future<Either<Failure, ParentWallet>> refreshMyWallet() =>
      guardAllowance(_tag, () async {
        final wallet = await _remote.getMyWallet();
        await _local.upsertParentWallet(wallet);
        return wallet;
      });

  @override
  Future<Either<Failure, MoneyMoveResult>> topUp(
    String childId,
    Money amount,
    String idempotencyKey,
  ) => guardAllowance(_tag, () async {
    final result = await _remote.topUp(childId, amount, idempotencyKey);
    await _cacheMove(result);
    return result;
  });

  @override
  Future<Either<Failure, MoneyMoveResult>> pullBack(
    String childId,
    Money amount,
    String idempotencyKey,
  ) => guardAllowance(_tag, () async {
    final result = await _remote.pullBack(childId, amount, idempotencyKey);
    await _cacheMove(result);
    return result;
  });

  /// Writes the new child figures and the parent's new balance to the cache,
  /// so every screen following the cache updates at once.
  Future<void> _cacheMove(MoneyMoveResult result) async {
    await _local.upsertChildSummary(result.summary);
    await _cacheParentBalance(result.parentBalance);
  }

  Future<void> _cacheParentBalance(Money balance) async {
    final wallet = await _local.getParentWallet();
    if (wallet == null) {
      await _refreshWalletQuietly();
      return;
    }
    await _local.upsertParentWallet(
      ParentWallet(
        accountId: wallet.accountId,
        balance: balance,
        frozen: wallet.frozen,
      ),
    );
  }

  Future<void> _refreshWalletQuietly() async {
    try {
      await _local.upsertParentWallet(await _remote.getMyWallet());
    } on AllowanceApiException {
      // The next wallet refresh picks it up.
    }
  }

  @override
  Future<Either<Failure, CardInfo>> getChildCard(String childId) =>
      guardAllowance(_tag, () => _remote.getChildCard(childId));

  @override
  Future<Either<Failure, CardStatus>> pauseCard(String childId) =>
      guardAllowance(_tag, () async {
        final status = await _remote.pauseCard(childId);
        await _refreshSummaryQuietly(childId);
        return status;
      });

  @override
  Future<Either<Failure, CardStatus>> resumeCard(String childId) =>
      guardAllowance(_tag, () async {
        final status = await _remote.resumeCard(childId);
        await _refreshSummaryQuietly(childId);
        return status;
      });

  Future<void> _refreshSummaryQuietly(String childId) async {
    try {
      await _local.upsertChildSummary(await _remote.getChildSummary(childId));
    } on AllowanceApiException {
      // The allowanceUpdated socket event brings the new card status anyway.
    }
  }

  // ── US3 ─────────────────────────────────────────────────────────────────

  @override
  Future<Either<Failure, PayNowResult>> payNow(
    String childId,
    String payoutId,
  ) => guardAllowance(_tag, () async {
    final result = await _remote.payNow(childId, payoutId);
    await _local.upsertChildSummary(result.summary);
    await _refreshWalletQuietly();
    return result;
  });
}
