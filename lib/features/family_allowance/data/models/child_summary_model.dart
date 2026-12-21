import 'dart:convert';

import '../../domain/entities/child_summary.dart';
import 'allowance_request_model.dart';
import 'json_read.dart';

class ChildSummaryModel extends ChildSummary {
  const ChildSummaryModel({
    required super.childId,
    required super.childName,
    required super.rev,
    required super.balance,
    required super.spentToday,
    required super.effectiveDailyLimit,
    required super.availableToday,
    required super.spentThisMonth,
    required super.allowancePaidThisMonth,
    required super.leftThisMonth,
    super.allowanceWindow,
    required super.cardStatus,
    super.pendingRequest,
    super.lastResolvedRequest,
    super.failedPayout,
    required super.limits,
    super.nextDay,
    required super.updatedAt,
    super.syncedAt,
  });

  factory ChildSummaryModel.fromJson(
    Map<String, dynamic> json, {
    DateTime? syncedAt,
  }) {
    final window = readMap(json['allowanceWindow']);
    final pending = readMap(json['pendingRequest']);
    final lastResolved = readMap(json['lastResolvedRequest']);
    final failed = readMap(json['failedPayout']);
    final limits = readMap(json['limits']);
    final nextDay = readMap(json['nextDay']);
    final nextDayStartsAt = nextDay == null
        ? null
        : readDate(nextDay['startsAt']);
    return ChildSummaryModel(
      childId: readString(json['childId']),
      childName: readString(json['childName']),
      rev: readInt(json['rev']),
      balance: readMoney(json['balanceHalalas']),
      spentToday: readMoney(json['spentTodayHalalas']),
      effectiveDailyLimit: readMoney(json['effectiveDailyLimitHalalas']),
      availableToday: readMoney(json['availableTodayHalalas']),
      spentThisMonth: readMoney(json['spentThisMonthHalalas']),
      allowancePaidThisMonth: readMoney(json['allowancePaidThisMonthHalalas']),
      leftThisMonth: readMoney(json['leftThisMonthHalalas']),
      allowanceWindow: window == null
          ? null
          : AllowanceWindow(
              from: readString(window['from']),
              to: readString(window['to']),
            ),
      cardStatus: CardStatus.fromWire(readStringOrNull(json['cardStatus'])),
      pendingRequest: pending == null
          ? null
          : AllowanceRequestModel.fromJson(pending),
      lastResolvedRequest: lastResolved == null
          ? null
          : AllowanceRequestModel.fromJson(lastResolved),
      failedPayout: failed == null
          ? null
          : FailedPayout(
              payoutId: readString(failed['payoutId']),
              month: readString(failed['month']),
              amount: readMoney(failed['amountHalalas']),
              failureReason: PayoutFailureReason.fromWire(
                readStringOrNull(failed['failureReason']),
              ),
              payableUntil: readStringOrNull(failed['payableUntil']),
            ),
      limits: limits == null
          ? AllowanceLimits.empty
          : AllowanceLimits(
              dailyLimit: readMoney(limits['dailyLimitHalalas']),
              perPurchaseMax: readMoney(limits['perPurchaseMaxHalalas']),
              maxRequest: readMoney(limits['maxRequestHalalas']),
            ),
      nextDay: nextDayStartsAt == null
          ? null
          : NextDay(
              startsAt: nextDayStartsAt,
              availableToday: readMoney(nextDay!['availableTodayHalalas']),
            ),
      updatedAt:
          readDate(json['updatedAt']) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      syncedAt: syncedAt,
    );
  }

  factory ChildSummaryModel.fromEntity(ChildSummary e, {DateTime? syncedAt}) {
    return ChildSummaryModel(
      childId: e.childId,
      childName: e.childName,
      rev: e.rev,
      balance: e.balance,
      spentToday: e.spentToday,
      effectiveDailyLimit: e.effectiveDailyLimit,
      availableToday: e.availableToday,
      spentThisMonth: e.spentThisMonth,
      allowancePaidThisMonth: e.allowancePaidThisMonth,
      leftThisMonth: e.leftThisMonth,
      allowanceWindow: e.allowanceWindow,
      cardStatus: e.cardStatus,
      pendingRequest: e.pendingRequest,
      lastResolvedRequest: e.lastResolvedRequest,
      failedPayout: e.failedPayout,
      limits: e.limits,
      nextDay: e.nextDay,
      updatedAt: e.updatedAt,
      syncedAt: syncedAt ?? e.syncedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'childId': childId,
    'childName': childName,
    'rev': rev,
    'currency': 'SAR',
    'balanceHalalas': balance.halalas,
    'spentTodayHalalas': spentToday.halalas,
    'effectiveDailyLimitHalalas': effectiveDailyLimit.halalas,
    'availableTodayHalalas': availableToday.halalas,
    'spentThisMonthHalalas': spentThisMonth.halalas,
    'allowancePaidThisMonthHalalas': allowancePaidThisMonth.halalas,
    'leftThisMonthHalalas': leftThisMonth.halalas,
    'allowanceWindow': allowanceWindow == null
        ? null
        : {'from': allowanceWindow!.from, 'to': allowanceWindow!.to},
    'cardStatus': cardStatus.wireName,
    'pendingRequest': pendingRequest == null
        ? null
        : AllowanceRequestModel.fromEntity(pendingRequest!).toJson(),
    'lastResolvedRequest': lastResolvedRequest == null
        ? null
        : AllowanceRequestModel.fromEntity(lastResolvedRequest!).toJson(),
    'failedPayout': failedPayout == null
        ? null
        : {
            'payoutId': failedPayout!.payoutId,
            'month': failedPayout!.month,
            'amountHalalas': failedPayout!.amount.halalas,
            'failureReason': failedPayout!.failureReason.wireName,
            'payableUntil': failedPayout!.payableUntil,
          },
    'limits': {
      'dailyLimitHalalas': limits.dailyLimit.halalas,
      'perPurchaseMaxHalalas': limits.perPurchaseMax.halalas,
      'maxRequestHalalas': limits.maxRequest.halalas,
    },
    'nextDay': nextDay == null
        ? null
        : {
            'startsAt': writeDate(nextDay!.startsAt),
            'availableTodayHalalas': nextDay!.availableToday.halalas,
          },
    'updatedAt': writeDate(updatedAt),
  };

  Map<String, Object?> toDbMap() => {
    'child_user_id': childId,
    'summary_json': jsonEncode(toJson()),
    'rev': rev,
    'synced_at': toMillis(syncedAt),
  };

  static ChildSummaryModel? fromDbMap(Map<String, Object?> row) {
    final json = decodeJsonMap(row['summary_json']);
    if (json == null) return null;
    return ChildSummaryModel.fromJson(
      json,
      syncedAt: readDate(row['synced_at']),
    );
  }
}
