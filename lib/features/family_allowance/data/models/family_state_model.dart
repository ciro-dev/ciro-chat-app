import 'dart:convert';

import '../../domain/entities/child_summary.dart';
import '../../domain/entities/family_role.dart';
import 'child_list_item_model.dart';
import 'json_read.dart';

class FamilyStateModel extends FamilyState {
  const FamilyStateModel({
    required super.role,
    super.parent,
    super.children,
    super.syncedAt,
  });

  /// `GET /family/me` → `{ role, parent: { id, name, avatarUrl } | null, children: ChildListItem[] }`.
  factory FamilyStateModel.fromJson(
    Map<String, dynamic> json, {
    DateTime? syncedAt,
  }) {
    final parent = readMap(json['parent']);
    return FamilyStateModel(
      role: FamilyRole.fromWire(readStringOrNull(json['role'])),
      parent: parent == null ? null : _memberFromJson(parent),
      children: readMapList(
        json['children'],
      ).map(ChildListItemModel.fromJson).toList(growable: false),
      syncedAt: syncedAt,
    );
  }

  static FamilyMember _memberFromJson(Map<String, dynamic> json) =>
      FamilyMember(
        id: readString(json['id']),
        name: readString(json['name']),
        phone: readStringOrNull(json['phoneNumber']),
        avatarUrl: readStringOrNull(json['avatarUrl']),
      );

  List<ChildListItemModel> get childModels => children
      .map(
        (c) => c is ChildListItemModel
            ? c
            : ChildListItemModel(
                childId: c.childId,
                name: c.name,
                phoneNumber: c.phoneNumber,
                avatarUrl: c.avatarUrl,
                rev: c.rev,
                balance: c.balance,
                spentToday: c.spentToday,
                cardStatus: c.cardStatus,
                hasPendingRequest: c.hasPendingRequest,
              ),
      )
      .toList(growable: false);

  Map<String, Object?> toDbMap() => {
    'id': 1,
    'role': role.wireName,
    'parent_json': parent == null
        ? null
        : jsonEncode({
            'id': parent!.id,
            'name': parent!.name,
            'phoneNumber': parent!.phone,
            'avatarUrl': parent!.avatarUrl,
          }),
    'rev': 0,
    'synced_at': toMillis(syncedAt),
  };

  factory FamilyStateModel.fromDbMap(
    Map<String, Object?>? row,
    List<ChildListItem> children,
  ) {
    if (row == null) return const FamilyStateModel(role: FamilyRole.none);
    final parent = decodeJsonMap(row['parent_json']);
    return FamilyStateModel(
      role: FamilyRole.fromWire(readStringOrNull(row['role'])),
      parent: parent == null ? null : _memberFromJson(parent),
      children: children,
      syncedAt: readDate(row['synced_at']),
    );
  }
}
