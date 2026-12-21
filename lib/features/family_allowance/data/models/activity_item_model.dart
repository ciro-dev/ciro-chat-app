import '../../domain/entities/activity_item.dart';
import '../../domain/entities/spending_category.dart';
import 'json_read.dart';

class ActivityItemModel extends ActivityItem {
  const ActivityItemModel({
    required super.id,
    required super.childId,
    required super.occurredAt,
    required super.kind,
    required super.direction,
    required super.amount,
    super.merchantName,
    super.category,
    super.declineReason,
    super.requestId,
    super.payoutId,
    super.note,
    super.initiator,
  });

  /// [childId] comes from the request context, because the API row does not
  /// repeat it.
  factory ActivityItemModel.fromJson(
    Map<String, dynamic> json, {
    required String childId,
  }) {
    return ActivityItemModel(
      id: readString(json['id']),
      childId: readString(json['childId'], childId),
      occurredAt:
          readDate(json['occurredAt']) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      kind: ActivityKind.fromWire(readStringOrNull(json['kind'])),
      direction: MoneyDirection.fromWire(readStringOrNull(json['direction'])),
      amount: readMoney(json['amountHalalas']),
      merchantName: readStringOrNull(json['merchantName']),
      category: SpendingCategory.fromWire(readStringOrNull(json['category'])),
      declineReason: DeclineReason.fromWire(
        readStringOrNull(json['declineReason']),
      ),
      requestId: readStringOrNull(json['requestId']),
      payoutId: readStringOrNull(json['payoutId']),
      note: readStringOrNull(json['note']),
      initiator: readStringOrNull(json['initiator']),
    );
  }

  Map<String, Object?> toDbMap() => {
    'id': id,
    'child_user_id': childId,
    'kind': kind?.wireName,
    'direction': direction.wireName,
    'amount_halalas': amount.halalas,
    'merchant': merchantName,
    'category': category?.wireName,
    'decline_reason': declineReason?.wireName,
    'request_id': requestId,
    'payout_id': payoutId,
    'note': note,
    'initiator': initiator,
    'created_at': toMillis(occurredAt),
  };

  factory ActivityItemModel.fromDbMap(Map<String, Object?> row) {
    return ActivityItemModel(
      id: readString(row['id']),
      childId: readString(row['child_user_id']),
      occurredAt:
          readDate(row['created_at']) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      kind: ActivityKind.fromWire(readStringOrNull(row['kind'])),
      direction: MoneyDirection.fromWire(readStringOrNull(row['direction'])),
      amount: readMoney(row['amount_halalas']),
      merchantName: readStringOrNull(row['merchant']),
      category: SpendingCategory.fromWire(readStringOrNull(row['category'])),
      declineReason: DeclineReason.fromWire(
        readStringOrNull(row['decline_reason']),
      ),
      requestId: readStringOrNull(row['request_id']),
      payoutId: readStringOrNull(row['payout_id']),
      note: readStringOrNull(row['note']),
      initiator: readStringOrNull(row['initiator']),
    );
  }
}
