import 'package:injectable/injectable.dart';

import '../../../../core/theme/app_constants.dart';
import '../../domain/entities/money.dart';
import '../../domain/entities/spending_category.dart';
import '../models/simulation_models.dart';
import 'allowance_api.dart';

/// Hidden simulator endpoints (FR-060–062). Every request carries the
/// staging admin key; top-ups also carry an `Idempotency-Key`. The backend
/// does not register these routes in production.
@lazySingleton
class AllowanceDevRemoteDataSource {
  AllowanceDevRemoteDataSource(this._api);

  final AllowanceApi _api;

  Map<String, String> get _admin => {
    'x-admin-key': AppConstants.devAdminApiKey,
  };

  Future<SimulatedPurchaseModel> simulatePurchase({
    String? childId,
    required String merchantName,
    required SpendingCategory category,
    required Money amount,
  }) async {
    final data = await _api.post(
      '/dev/cards/simulate/purchase',
      headers: _admin,
      body: {
        if (childId != null) 'childId': childId,
        'merchantName': merchantName,
        'category': category.wireName,
        'amountHalalas': amount.halalas,
      },
    );
    return SimulatedPurchaseModel.fromJson(AllowanceApi.requireMap(data));
  }

  Future<SimulatedRefundModel> simulateRefund({
    String? childId,
    required String originalTransactionId,
    required Money amount,
  }) async {
    final data = await _api.post(
      '/dev/cards/simulate/refund',
      headers: _admin,
      body: {
        if (childId != null) 'childId': childId,
        'originalTransactionId': originalTransactionId,
        'amountHalalas': amount.halalas,
      },
    );
    return SimulatedRefundModel.fromJson(AllowanceApi.requireMap(data));
  }

  Future<ParentTopUpModel> simulateParentTopUp({
    required Money amount,
    required String idempotencyKey,
  }) async {
    final data = await _api.post(
      '/dev/wallet/simulate/top-up',
      headers: {..._admin, 'Idempotency-Key': idempotencyKey},
      body: {'amountHalalas': amount.halalas},
    );
    return ParentTopUpModel.fromJson(AllowanceApi.requireMap(data));
  }

  /// `job` is `payouts`, `reminders` or `request-expiry`.
  Future<JobRunModel> runJob({required String job, DateTime? asOf}) async {
    final data = await _api.post(
      '/dev/allowance/jobs/${Uri.encodeComponent(job)}/run',
      headers: _admin,
      body: {if (asOf != null) 'asOf': asOf.toUtc().toIso8601String()},
    );
    return JobRunModel.fromJson(job, AllowanceApi.requireMap(data));
  }
}
