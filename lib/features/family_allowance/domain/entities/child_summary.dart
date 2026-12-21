import 'package:equatable/equatable.dart';

import 'allowance_request.dart';
import 'allowance_settings.dart';
import 'money.dart';

enum CardStatus {
  active('active'),
  paused('paused'),
  inactive('inactive');

  const CardStatus(this.wireName);

  final String wireName;

  static CardStatus fromWire(String? value) {
    for (final s in values) {
      if (s.wireName == value) return s;
    }
    return inactive;
  }
}

enum PayoutFailureReason {
  insufficientFunds('INSUFFICIENT_FUNDS'),
  serviceUnavailable('SERVICE_UNAVAILABLE');

  const PayoutFailureReason(this.wireName);

  final String wireName;

  static PayoutFailureReason fromWire(String? value) =>
      value == serviceUnavailable.wireName
      ? serviceUnavailable
      : insufficientFunds;
}

class FailedPayout extends Equatable {
  final String payoutId;
  final String month;
  final Money amount;
  final PayoutFailureReason failureReason;
  final String? payableUntil;

  const FailedPayout({
    required this.payoutId,
    required this.month,
    required this.amount,
    required this.failureReason,
    this.payableUntil,
  });

  @override
  List<Object?> get props => [
    payoutId,
    month,
    amount,
    failureReason,
    payableUntil,
  ];
}

class AllowanceLimits extends Equatable {
  final Money dailyLimit;
  final Money perPurchaseMax;
  final Money maxRequest;

  const AllowanceLimits({
    required this.dailyLimit,
    required this.perPurchaseMax,
    required this.maxRequest,
  });

  static const AllowanceLimits empty = AllowanceLimits(
    dailyLimit: Money.zero,
    perPurchaseMax: Money.zero,
    maxRequest: Money.zero,
  );

  @override
  List<Object?> get props => [dailyLimit, perPurchaseMax, maxRequest];
}

class NextDay extends Equatable {
  final DateTime startsAt;
  final Money availableToday;

  const NextDay({required this.startsAt, required this.availableToday});

  @override
  List<Object?> get props => [startsAt, availableToday];
}

class AllowanceWindow extends Equatable {
  final String from;
  final String to;

  const AllowanceWindow({required this.from, required this.to});

  @override
  List<Object?> get props => [from, to];
}

class ChildSummary extends Equatable {
  final String childId;
  final String childName;
  final int rev;
  final Money balance;
  final Money spentToday;
  final Money effectiveDailyLimit;
  final Money availableToday;
  final Money spentThisMonth;
  final Money allowancePaidThisMonth;
  final Money leftThisMonth;
  final AllowanceWindow? allowanceWindow;
  final CardStatus cardStatus;
  final AllowanceRequest? pendingRequest;
  final AllowanceRequest? lastResolvedRequest;
  final FailedPayout? failedPayout;
  final AllowanceLimits limits;
  final NextDay? nextDay;
  final DateTime updatedAt;
  final DateTime? syncedAt;

  const ChildSummary({
    required this.childId,
    required this.childName,
    required this.rev,
    required this.balance,
    required this.spentToday,
    required this.effectiveDailyLimit,
    required this.availableToday,
    required this.spentThisMonth,
    required this.allowancePaidThisMonth,
    required this.leftThisMonth,
    this.allowanceWindow,
    required this.cardStatus,
    this.pendingRequest,
    this.lastResolvedRequest,
    this.failedPayout,
    required this.limits,
    this.nextDay,
    required this.updatedAt,
    this.syncedAt,
  });

  @override
  List<Object?> get props => [
    childId,
    childName,
    rev,
    balance,
    spentToday,
    effectiveDailyLimit,
    availableToday,
    spentThisMonth,
    allowancePaidThisMonth,
    leftThisMonth,
    allowanceWindow,
    cardStatus,
    pendingRequest,
    lastResolvedRequest,
    failedPayout,
    limits,
    nextDay,
    updatedAt,
    syncedAt,
  ];
}

/// One row of the parent's "My children" list.
class ChildListItem extends Equatable {
  final String childId;
  final String name;
  final String? phoneNumber;
  final String? avatarUrl;
  final int rev;
  final Money balance;
  final Money spentToday;
  final CardStatus cardStatus;
  final bool hasPendingRequest;

  const ChildListItem({
    required this.childId,
    required this.name,
    this.phoneNumber,
    this.avatarUrl,
    required this.rev,
    required this.balance,
    required this.spentToday,
    required this.cardStatus,
    required this.hasPendingRequest,
  });

  @override
  List<Object?> get props => [
    childId,
    name,
    phoneNumber,
    avatarUrl,
    rev,
    balance,
    spentToday,
    cardStatus,
    hasPendingRequest,
  ];
}

/// The signed-in child's own cached view.
class ChildSelf extends Equatable {
  final String childUserId;
  final ChildSummary? summary;
  final AllowanceSettings? settings;
  final DateTime? syncedAt;

  const ChildSelf({
    required this.childUserId,
    this.summary,
    this.settings,
    this.syncedAt,
  });

  @override
  List<Object?> get props => [childUserId, summary, settings, syncedAt];
}
