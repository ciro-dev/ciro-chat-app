import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:fpdart/fpdart.dart';

import '../entities/activity_item.dart';
import '../entities/activity_page.dart';
import '../entities/allowance_settings.dart';
import '../entities/child_summary.dart';
import '../entities/family_role.dart';
import '../entities/money.dart';
import '../entities/money_move.dart';

abstract class AllowanceRepository {
  Stream<ChildSummary?> watchChildSummary(String childId);

  /// The signed-in child's own summary and read-only settings.
  Stream<ChildSelf?> watchChildSelf();

  /// Parent side: one child's settings.
  Stream<AllowanceSettings?> watchSettings(String childId);

  Future<Either<Failure, ChildSummary>> refreshChildSummary(String childId);

  Future<Either<Failure, ChildSummary>> refreshMySummary();

  Future<Either<Failure, AllowanceSettings>> refreshChildSettings(
    String childId,
  );

  Future<Either<Failure, AllowanceSettings>> refreshMySettings();

  /// Online-only write (constitution III): no queue, no optimistic update.
  Future<Either<Failure, AllowanceSettings>> updateSettings(
    AllowanceSettings settings,
  );

  // ── US4/US7: the activity list ──────────────────────────────────────────

  /// Cached rows for one child, newest first.
  Stream<List<ActivityItem>> watchTransactions(String childId, {int? limit});

  /// Loads one page of the signed-in child's own list into the cache.
  /// Pass the previous page's `nextCursor` to continue.
  Future<Either<Failure, ActivityPage>> fetchMyTransactions({String? cursor});

  /// Parent side: one page of a child's list.
  Future<Either<Failure, ActivityPage>> fetchChildTransactions(
    String childId, {
    String? cursor,
  });

  // ── US6: the parent's real wallet, money controls and the card ──────────

  /// The signed-in user's own wallet balance (FR-026).
  Stream<ParentWallet?> watchParentWallet();

  Future<Either<Failure, ParentWallet>> refreshMyWallet();

  /// Online-only (constitution III). [idempotencyKey] is created once per
  /// intent by the caller and reused on retry.
  Future<Either<Failure, MoneyMoveResult>> topUp(
    String childId,
    Money amount,
    String idempotencyKey,
  );

  Future<Either<Failure, MoneyMoveResult>> pullBack(
    String childId,
    Money amount,
    String idempotencyKey,
  );

  Future<Either<Failure, CardInfo>> getChildCard(String childId);

  Future<Either<Failure, CardStatus>> pauseCard(String childId);

  Future<Either<Failure, CardStatus>> resumeCard(String childId);

  // ── US3: Pay now ────────────────────────────────────────────────────────

  Future<Either<Failure, PayNowResult>> payNow(String childId, String payoutId);
}
