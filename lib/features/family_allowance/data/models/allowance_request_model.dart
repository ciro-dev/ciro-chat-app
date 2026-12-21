import '../../domain/entities/allowance_request.dart';
import 'json_read.dart';

class AllowanceRequestModel extends AllowanceRequest {
  final String? parentUserId;

  const AllowanceRequestModel({
    required super.id,
    required super.childId,
    required super.childName,
    required super.amount,
    required super.reason,
    required super.source,
    required super.status,
    super.approvedAmount,
    super.parentNote,
    required super.createdAt,
    required super.expiresAt,
    super.resolvedAt,
    super.exceedsPerPurchaseMax,
    this.parentUserId,
  });

  factory AllowanceRequestModel.fromJson(Map<String, dynamic> json) {
    final createdAt =
        readDate(json['createdAt']) ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
    return AllowanceRequestModel(
      id: readString(json['id'] ?? json['_id']),
      childId: readString(json['childId']),
      childName: readString(json['childName']),
      amount: readMoney(json['amountHalalas']),
      reason: RequestReason.fromWire(readStringOrNull(json['reason'])),
      source: RequestSource.fromWire(readStringOrNull(json['source'])),
      status: RequestStatus.fromWire(readStringOrNull(json['status'])),
      approvedAmount: readMoneyOrNull(json['approvedAmountHalalas']),
      parentNote: readStringOrNull(json['parentNote']),
      createdAt: createdAt,
      expiresAt:
          readDate(json['expiresAt']) ??
          createdAt.add(const Duration(hours: 24)),
      resolvedAt: readDate(json['resolvedAt']),
      exceedsPerPurchaseMax: readBool(json['exceedsPerPurchaseMax']),
      parentUserId: readStringOrNull(json['parentUserId']),
    );
  }

  factory AllowanceRequestModel.fromEntity(AllowanceRequest e) {
    if (e is AllowanceRequestModel) return e;
    return AllowanceRequestModel(
      id: e.id,
      childId: e.childId,
      childName: e.childName,
      amount: e.amount,
      reason: e.reason,
      source: e.source,
      status: e.status,
      approvedAmount: e.approvedAmount,
      parentNote: e.parentNote,
      createdAt: e.createdAt,
      expiresAt: e.expiresAt,
      resolvedAt: e.resolvedAt,
      exceedsPerPurchaseMax: e.exceedsPerPurchaseMax,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'childId': childId,
    'childName': childName,
    'amountHalalas': amount.halalas,
    'currency': 'SAR',
    'reason': reason.wireName,
    'source': source.wireName,
    'status': status.wireName,
    'approvedAmountHalalas': approvedAmount?.halalas,
    'parentNote': parentNote,
    'createdAt': writeDate(createdAt),
    'expiresAt': writeDate(expiresAt),
    'resolvedAt': writeDate(resolvedAt),
    'exceedsPerPurchaseMax': exceedsPerPurchaseMax,
  };

  Map<String, Object?> toDbMap() => {
    'id': id,
    'child_user_id': childId,
    'child_name': childName,
    'parent_user_id': parentUserId,
    'amount_halalas': amount.halalas,
    'reason': reason.wireName,
    'status': status.wireName,
    'approved_amount_halalas': approvedAmount?.halalas,
    'parent_note': parentNote,
    'source': source.wireName,
    'exceeds_per_purchase_max': exceedsPerPurchaseMax ? 1 : 0,
    'created_at': toMillis(createdAt),
    'expires_at': toMillis(expiresAt),
    'resolved_at': toMillis(resolvedAt),
  };

  factory AllowanceRequestModel.fromDbMap(Map<String, Object?> row) {
    return AllowanceRequestModel(
      id: readString(row['id']),
      childId: readString(row['child_user_id']),
      childName: readString(row['child_name']),
      parentUserId: readStringOrNull(row['parent_user_id']),
      amount: readMoney(row['amount_halalas']),
      reason: RequestReason.fromWire(readStringOrNull(row['reason'])),
      source: RequestSource.fromWire(readStringOrNull(row['source'])),
      status: RequestStatus.fromWire(readStringOrNull(row['status'])),
      approvedAmount: readMoneyOrNull(row['approved_amount_halalas']),
      parentNote: readStringOrNull(row['parent_note']),
      exceedsPerPurchaseMax: readBool(row['exceeds_per_purchase_max']),
      createdAt:
          readDate(row['created_at']) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      expiresAt:
          readDate(row['expires_at']) ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
      resolvedAt: readDate(row['resolved_at']),
    );
  }
}
