import 'dart:convert';

import '../../domain/entities/child_summary.dart';
import 'json_read.dart';

class ChildListItemModel extends ChildListItem {
  const ChildListItemModel({
    required super.childId,
    required super.name,
    super.phoneNumber,
    super.avatarUrl,
    required super.rev,
    required super.balance,
    required super.spentToday,
    required super.cardStatus,
    required super.hasPendingRequest,
  });

  factory ChildListItemModel.fromJson(Map<String, dynamic> json) {
    return ChildListItemModel(
      childId: readString(json['childId'] ?? json['id']),
      name: readString(json['name']),
      phoneNumber: readStringOrNull(json['phoneNumber']),
      avatarUrl: readStringOrNull(json['avatarUrl']),
      rev: readInt(json['rev']),
      balance: readMoney(json['balanceHalalas']),
      spentToday: readMoney(json['spentTodayHalalas']),
      cardStatus: CardStatus.fromWire(readStringOrNull(json['cardStatus'])),
      hasPendingRequest: readBool(json['hasPendingRequest']),
    );
  }

  /// Keeps a list row in step with a newer summary for the same child.
  factory ChildListItemModel.mergeSummary(
    ChildListItem item,
    ChildSummary summary,
  ) {
    return ChildListItemModel(
      childId: item.childId,
      name: summary.childName.isNotEmpty ? summary.childName : item.name,
      phoneNumber: item.phoneNumber,
      avatarUrl: item.avatarUrl,
      rev: summary.rev,
      balance: summary.balance,
      spentToday: summary.spentToday,
      cardStatus: summary.cardStatus,
      hasPendingRequest: summary.pendingRequest != null,
    );
  }

  Map<String, dynamic> toJson() => {
    'childId': childId,
    'name': name,
    'phoneNumber': phoneNumber,
    'avatarUrl': avatarUrl,
    'rev': rev,
    'balanceHalalas': balance.halalas,
    'spentTodayHalalas': spentToday.halalas,
    'currency': 'SAR',
    'cardStatus': cardStatus.wireName,
    'hasPendingRequest': hasPendingRequest,
  };

  Map<String, Object?> toDbMap({DateTime? syncedAt}) => {
    'child_user_id': childId,
    'name': name,
    'phone': phoneNumber,
    'avatar_url': avatarUrl,
    'item_json': jsonEncode(toJson()),
    'rev': rev,
    'synced_at': toMillis(syncedAt),
  };

  static ChildListItemModel? fromDbMap(Map<String, Object?> row) {
    final json = decodeJsonMap(row['item_json']);
    if (json == null) return null;
    return ChildListItemModel.fromJson(json);
  }
}
