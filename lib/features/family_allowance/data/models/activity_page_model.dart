import '../../domain/entities/activity_page.dart';
import 'activity_item_model.dart';
import 'json_read.dart';

class ActivityPageModel extends ActivityPage {
  const ActivityPageModel({required super.items, super.nextCursor});

  /// `{ items: ActivityItem[], nextCursor }`. [childId] is the child the list
  /// belongs to (the API rows do not repeat it).
  factory ActivityPageModel.fromJson(
    Map<String, dynamic> json, {
    required String childId,
  }) {
    return ActivityPageModel(
      items: readMapList(json['items'])
          .map((m) => ActivityItemModel.fromJson(m, childId: childId))
          .toList(growable: false),
      nextCursor: readStringOrNull(json['nextCursor']),
    );
  }
}
