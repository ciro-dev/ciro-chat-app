import 'package:fpdart/fpdart.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/error/failures.dart';
import '../../domain/entities/child_summary.dart';
import '../../domain/entities/family_role.dart';
import '../../domain/entities/money.dart';
import '../../domain/entities/simulation.dart';
import '../../domain/entities/spending_category.dart';
import '../../domain/repositories/allowance_dev_repository.dart';
import '../datasources/allowance_dev_remote_data_source.dart';
import '../datasources/allowance_local_data_source.dart';
import 'allowance_guard.dart';

@LazySingleton(as: AllowanceDevRepository)
class AllowanceDevRepositoryImpl implements AllowanceDevRepository {
  AllowanceDevRepositoryImpl(this._remote, this._local);

  final AllowanceDevRemoteDataSource _remote;
  final AllowanceLocalDataSource _local;

  static const _tag = 'AllowanceDevRepo';

  @override
  Future<Either<Failure, SimulatedPurchase>> simulatePurchase({
    String? childId,
    required String merchantName,
    required SpendingCategory category,
    required Money amount,
  }) => guardAllowance(_tag, () async {
    final result = await _remote.simulatePurchase(
      childId: childId,
      merchantName: merchantName,
      category: category,
      amount: amount,
    );
    await _cacheSummary(childId, result.summary);
    return result;
  });

  @override
  Future<Either<Failure, SimulatedRefund>> simulateRefund({
    String? childId,
    required String originalTransactionId,
    required Money amount,
  }) => guardAllowance(_tag, () async {
    final result = await _remote.simulateRefund(
      childId: childId,
      originalTransactionId: originalTransactionId,
      amount: amount,
    );
    await _cacheSummary(childId, result.summary);
    return result;
  });

  @override
  Future<Either<Failure, ParentTopUp>> simulateParentTopUp({
    required Money amount,
    required String idempotencyKey,
  }) => guardAllowance(_tag, () async {
    final result = await _remote.simulateParentTopUp(
      amount: amount,
      idempotencyKey: idempotencyKey,
    );
    final wallet = await _local.getParentWallet();
    if (wallet != null) {
      await _local.upsertParentWallet(
        ParentWallet(
          accountId: wallet.accountId,
          balance: result.balance,
          frozen: wallet.frozen,
        ),
      );
    }
    return result;
  });

  @override
  Future<Either<Failure, JobRun>> runJob({
    required String job,
    DateTime? asOf,
  }) => guardAllowance(_tag, () => _remote.runJob(job: job, asOf: asOf));

  /// A parent acting for [childId] feeds the children cache; a child acting
  /// on their own card feeds their own cache.
  Future<void> _cacheSummary(String? childId, ChildSummary? summary) async {
    if (summary == null) return;
    if (childId != null) {
      await _local.upsertChildSummary(summary);
    } else {
      await _local.upsertChildSelfSummary(summary);
    }
  }
}
