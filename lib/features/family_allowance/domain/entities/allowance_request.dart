import 'package:equatable/equatable.dart';

import 'money.dart';

enum RequestStatus {
  pending('pending'),
  approved('approved'),
  partiallyApproved('partially_approved'),
  declined('declined'),
  expired('expired'),
  cancelled('cancelled');

  const RequestStatus(this.wireName);

  final String wireName;

  bool get isTerminal => this != pending;

  static RequestStatus fromWire(String? value) {
    for (final s in values) {
      if (s.wireName == value) return s;
    }
    return pending;
  }
}

enum RequestReason {
  food('food'),
  transport('transport'),
  school('school'),
  other('other');

  const RequestReason(this.wireName);

  final String wireName;

  static RequestReason fromWire(String? value) {
    for (final r in values) {
      if (r.wireName == value) return r;
    }
    return other;
  }
}

enum RequestSource {
  phone('phone'),
  watch('watch');

  const RequestSource(this.wireName);

  final String wireName;

  static RequestSource fromWire(String? value) =>
      value == watch.wireName ? watch : phone;
}

class AllowanceRequest extends Equatable {
  final String id;
  final String childId;
  final String childName;
  final Money amount;
  final RequestReason reason;
  final RequestSource source;
  final RequestStatus status;
  final Money? approvedAmount;
  final String? parentNote;
  final DateTime createdAt;
  final DateTime expiresAt;
  final DateTime? resolvedAt;
  final bool exceedsPerPurchaseMax;

  const AllowanceRequest({
    required this.id,
    required this.childId,
    required this.childName,
    required this.amount,
    required this.reason,
    required this.source,
    required this.status,
    this.approvedAmount,
    this.parentNote,
    required this.createdAt,
    required this.expiresAt,
    this.resolvedAt,
    this.exceedsPerPurchaseMax = false,
  });

  @override
  List<Object?> get props => [
    id,
    childId,
    childName,
    amount,
    reason,
    source,
    status,
    approvedAmount,
    parentNote,
    createdAt,
    expiresAt,
    resolvedAt,
    exceedsPerPurchaseMax,
  ];
}
