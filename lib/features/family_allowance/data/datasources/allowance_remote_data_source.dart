import 'package:injectable/injectable.dart';

import '../../domain/entities/child_summary.dart';
import '../../domain/entities/money.dart';
import '../models/activity_page_model.dart';
import '../models/allowance_settings_model.dart';
import '../models/child_summary_model.dart';
import '../models/money_move_models.dart';
import '../models/wallet_balance_model.dart';
import 'allowance_api.dart';

@lazySingleton
class AllowanceRemoteDataSource {
  AllowanceRemoteDataSource(this._api);

  final AllowanceApi _api;

  Future<ChildSummaryModel> getChildSummary(String childId) async {
    final data = await _api.get(
      '/allowance/children/${Uri.encodeComponent(childId)}/summary',
    );
    return ChildSummaryModel.fromJson(AllowanceApi.requireMap(data));
  }

  Future<ChildSummaryModel> getMySummary() async {
    final data = await _api.get('/allowance/me/summary');
    return ChildSummaryModel.fromJson(AllowanceApi.requireMap(data));
  }

  Future<AllowanceSettingsModel> getChildSettings(String childId) async {
    final data = await _api.get(
      '/allowance/children/${Uri.encodeComponent(childId)}/settings',
    );
    return AllowanceSettingsModel.fromJson(AllowanceApi.requireMap(data));
  }

  Future<AllowanceSettingsModel> getMySettings() async {
    final data = await _api.get('/allowance/me/settings');
    return AllowanceSettingsModel.fromJson(AllowanceApi.requireMap(data));
  }

  Future<AllowanceSettingsModel> updateSettings(
    AllowanceSettingsModel settings,
  ) async {
    final data = await _api.put(
      '/allowance/children/${Uri.encodeComponent(settings.childId)}/settings',
      body: settings.toRequestJson(),
    );
    return AllowanceSettingsModel.fromJson(AllowanceApi.requireMap(data));
  }

  // ── US4/US7: the activity list ─────────────────────────────────────────

  Future<ActivityPageModel> getMyTransactions({
    required String childId,
    String? cursor,
    int? limit,
  }) async {
    final data = await _api.get(
      '/allowance/me/transactions',
      query: _page(cursor, limit),
    );
    return ActivityPageModel.fromJson(
      AllowanceApi.requireMap(data),
      childId: childId,
    );
  }

  Future<ActivityPageModel> getChildTransactions(
    String childId, {
    String? cursor,
    int? limit,
  }) async {
    final data = await _api.get(
      '/allowance/children/${Uri.encodeComponent(childId)}/transactions',
      query: _page(cursor, limit),
    );
    return ActivityPageModel.fromJson(
      AllowanceApi.requireMap(data),
      childId: childId,
    );
  }

  static Map<String, dynamic> _page(String? cursor, int? limit) => {
    if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
    if (limit != null) 'limit': limit,
  };

  // ── US6: money controls and card ────────────────────────────────────────

  /// `GET /wallet/me` (FR-026).
  Future<WalletBalanceModel> getMyWallet() async {
    final data = await _api.get('/wallet/me');
    return WalletBalanceModel.fromJson(AllowanceApi.requireMap(data));
  }

  Future<MoneyMoveResultModel> topUp(
    String childId,
    Money amount,
    String idempotencyKey,
  ) => _move('top-ups', childId, amount, idempotencyKey);

  Future<MoneyMoveResultModel> pullBack(
    String childId,
    Money amount,
    String idempotencyKey,
  ) => _move('pull-backs', childId, amount, idempotencyKey);

  Future<MoneyMoveResultModel> _move(
    String route,
    String childId,
    Money amount,
    String key,
  ) async {
    final data = await _api.post(
      '/allowance/children/${Uri.encodeComponent(childId)}/$route',
      body: {'amountHalalas': amount.halalas},
      headers: {'Idempotency-Key': key},
    );
    return MoneyMoveResultModel.fromJson(AllowanceApi.requireMap(data));
  }

  Future<CardInfoModel> getChildCard(String childId) async {
    final data = await _api.get(
      '/cards/children/${Uri.encodeComponent(childId)}',
    );
    return CardInfoModel.fromJson(AllowanceApi.requireMap(data));
  }

  Future<CardStatus> pauseCard(String childId) => _setCard(childId, 'pause');

  Future<CardStatus> resumeCard(String childId) => _setCard(childId, 'resume');

  Future<CardStatus> _setCard(String childId, String op) async {
    final data = await _api.post(
      '/cards/children/${Uri.encodeComponent(childId)}/$op',
    );
    return CardStatus.fromWire(
      AllowanceApi.requireMap(data)['status'] as String?,
    );
  }

  // ── US3: Pay now ────────────────────────────────────────────────────────

  Future<PayNowResultModel> payNow(String childId, String payoutId) async {
    final data = await _api.post(
      '/allowance/children/${Uri.encodeComponent(childId)}/payouts/${Uri.encodeComponent(payoutId)}/pay',
    );
    return PayNowResultModel.fromJson(AllowanceApi.requireMap(data));
  }
}
