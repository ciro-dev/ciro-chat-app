import '../../domain/entities/allowance_request.dart';
import '../../domain/entities/request_outcome.dart';
import 'allowance_request_model.dart';
import 'child_summary_model.dart';
import 'json_read.dart';

class RequestPageModel extends RequestPage {
  const RequestPageModel({required super.items, super.nextCursor});

  factory RequestPageModel.fromJson(Map<String, dynamic> json) =>
      RequestPageModel(
        items: readMapList(
          json['items'],
        ).map(AllowanceRequestModel.fromJson).toList(growable: false),
        nextCursor: readStringOrNull(json['nextCursor']),
      );
}

class ApproveResultModel extends ApproveResult {
  const ApproveResultModel({required super.request, required super.summary});

  /// `{ request, summary }`.
  factory ApproveResultModel.fromJson(Map<String, dynamic> json) {
    final request = readMap(json['request']);
    final summary = readMap(json['summary']);
    if (request == null || summary == null) {
      throw const FormatException(
        'approve response is missing request or summary',
      );
    }
    return ApproveResultModel(
      request: AllowanceRequestModel.fromJson(request),
      summary: ChildSummaryModel.fromJson(summary),
    );
  }
}

/// Reads the request carried in a 409 body: `data.pending` for
/// `REQUEST_ALREADY_PENDING`, `data.request` for `REQUEST_ALREADY_RESOLVED`.
AllowanceRequest? requestFromFailureData(
  Map<String, dynamic>? data,
  String key,
) {
  final raw = readMap(data?[key]);
  return raw == null ? null : AllowanceRequestModel.fromJson(raw);
}
