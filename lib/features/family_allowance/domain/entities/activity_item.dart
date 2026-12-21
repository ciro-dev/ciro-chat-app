import 'package:equatable/equatable.dart';

import 'money.dart';
import 'spending_category.dart';

enum ActivityKind {
  purchase('purchase'),
  purchaseDeclined('purchase_declined'),
  refund('refund'),
  purchaseReversal('purchase_reversal'),
  allowancePayout('allowance_payout'),
  payoutFailed('payout_failed'),
  topUp('top_up'),
  pullBack('pull_back'),
  requestApproved('request_approved'),
  requestDeclined('request_declined'),
  requestExpired('request_expired'),
  requestCancelled('request_cancelled'),
  unlinkReturn('unlink_return');

  const ActivityKind(this.wireName);

  final String wireName;

  static ActivityKind? fromWire(String? value) {
    for (final k in values) {
      if (k.wireName == value) return k;
    }
    return null;
  }
}

enum MoneyDirection {
  incoming('in'),
  outgoing('out'),
  none('none');

  const MoneyDirection(this.wireName);

  final String wireName;

  static MoneyDirection fromWire(String? value) {
    for (final d in values) {
      if (d.wireName == value) return d;
    }
    return none;
  }
}

enum DeclineReason {
  cardInactive('CARD_INACTIVE'),
  cardPaused('CARD_PAUSED'),
  blockedCategory('BLOCKED_CATEGORY'),
  overPerPurchaseLimit('OVER_PER_PURCHASE_LIMIT'),
  overDailyLimit('OVER_DAILY_LIMIT'),
  insufficientBalance('INSUFFICIENT_BALANCE'),
  serviceUnavailable('SERVICE_UNAVAILABLE');

  const DeclineReason(this.wireName);

  final String wireName;

  static DeclineReason? fromWire(String? value) {
    if (value == null) return null;
    for (final r in values) {
      if (r.wireName == value) return r;
    }
    return serviceUnavailable;
  }
}

class ActivityItem extends Equatable {
  final String id;
  final String childId;
  final DateTime occurredAt;
  final ActivityKind? kind;
  final MoneyDirection direction;
  final Money amount;
  final String? merchantName;
  final SpendingCategory? category;
  final DeclineReason? declineReason;
  final String? requestId;
  final String? payoutId;
  final String? note;
  final String? initiator;

  const ActivityItem({
    required this.id,
    required this.childId,
    required this.occurredAt,
    required this.kind,
    required this.direction,
    required this.amount,
    this.merchantName,
    this.category,
    this.declineReason,
    this.requestId,
    this.payoutId,
    this.note,
    this.initiator,
  });

  @override
  List<Object?> get props => [
    id,
    childId,
    occurredAt,
    kind,
    direction,
    amount,
    merchantName,
    category,
    declineReason,
    requestId,
    payoutId,
    note,
    initiator,
  ];
}
