import 'package:injectable/injectable.dart';

import '../../domain/entities/allowance_request.dart';
import '../../domain/entities/money.dart';
import '../models/allowance_request_model.dart';
import '../models/request_models.dart';
import 'allowance_api.dart';

@lazySingleton
class AllowanceRequestsRemoteDataSource {
  AllowanceRequestsRemoteDataSource(this._api);

  final AllowanceApi _api;

  Future<AllowanceRequestModel> create(
    Money amount,
    RequestReason reason,
    RequestSource source,
  ) async {
    final data = await _api.post(
      '/allowance-requests',
      body: {
        'amountHalalas': amount.halalas,
        'reason': reason.wireName,
        'source': source.wireName,
      },
    );
    return AllowanceRequestModel.fromJson(AllowanceApi.requireMap(data));
  }

  Future<RequestPageModel> listMine({String? cursor, int? limit}) async {
    final data = await _api.get(
      '/allowance-requests/me',
      query: _query(cursor: cursor, limit: limit),
    );
    return RequestPageModel.fromJson(AllowanceApi.requireMap(data));
  }

  Future<AllowanceRequestModel> cancel(String id) async {
    final data = await _api.post(
      '/allowance-requests/${Uri.encodeComponent(id)}/cancel',
    );
    return AllowanceRequestModel.fromJson(AllowanceApi.requireMap(data));
  }

  /// `GET /allowance-requests?status=pending|resolved`.
  Future<RequestPageModel> listForParent({
    required bool pending,
    String? cursor,
    int? limit,
  }) async {
    final data = await _api.get(
      '/allowance-requests',
      query: _query(
        status: pending ? 'pending' : 'resolved',
        cursor: cursor,
        limit: limit,
      ),
    );
    return RequestPageModel.fromJson(AllowanceApi.requireMap(data));
  }

  Future<ApproveResultModel> approve(
    String id,
    Money amount, {
    String? note,
  }) async {
    final data = await _api.post(
      '/allowance-requests/${Uri.encodeComponent(id)}/approve',
      body: {
        'amountHalalas': amount.halalas,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      },
    );
    return ApproveResultModel.fromJson(AllowanceApi.requireMap(data));
  }

  Future<AllowanceRequestModel> decline(String id, {String? note}) async {
    final data = await _api.post(
      '/allowance-requests/${Uri.encodeComponent(id)}/decline',
      body: {if (note != null && note.trim().isNotEmpty) 'note': note.trim()},
    );
    final map = AllowanceApi.requireMap(data);
    return AllowanceRequestModel.fromJson(
      AllowanceApi.requireMap(map['request']),
    );
  }

  static Map<String, dynamic> _query({
    String? status,
    String? cursor,
    int? limit,
  }) => {
    if (status != null) 'status': status,
    if (cursor != null && cursor.isNotEmpty) 'cursor': cursor,
    if (limit != null) 'limit': limit,
  };
}
