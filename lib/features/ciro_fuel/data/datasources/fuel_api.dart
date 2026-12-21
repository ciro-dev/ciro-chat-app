import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/network/dio_client.dart';
import '../../domain/entities/fuel_failure.dart';
import '../models/fuel_json.dart';
import 'fuel_error_mapper.dart';

/// HTTP helper for every Ciro Fuel remote data source. It rides on
/// [DioClient] (base URL, Bearer token, refresh on 401), unwraps the
/// `{ success, data }` envelope and throws a [FuelFailure] on any error.
@lazySingleton
class FuelApi {
  FuelApi(this._client);

  final DioClient _client;

  Dio get _dio => _client.dio;

  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? query,
    FuelOperation op = FuelOperation.read,
  }) => _send(op, () => _dio.get<dynamic>(path, queryParameters: query));

  /// The largest `limit` a paged list accepts (API.md §1, Pagination).
  static const maxPageSize = 100;

  /// Stops a paged read that never ends: 20 pages of 100 rows.
  static const maxPages = 20;

  /// One page of a **paged** list: `{ items, nextCursor }`, newest first.
  Future<FuelPage> getPage(
    String path, {
    Map<String, dynamic>? query,
    String? cursor,
    int limit = maxPageSize,
    FuelOperation op = FuelOperation.read,
  }) async {
    final data = await get(
      path,
      query: {...?query, 'limit': limit, 'cursor': ?cursor},
      op: op,
    );
    // A bare list is a server from before paging: it is the whole list.
    if (data is List) return FuelPage(readMapList(data), null);
    final map = readMap(data);
    return FuelPage(
      readMapList(map?['items']),
      readStringOrNull(map?['nextCursor']),
    );
  }

  /// Every page of a **paged** list, following `nextCursor` until it is
  /// `null` (or [maxPages] pages were read).
  Future<List<Map<String, dynamic>>> getAll(
    String path, {
    Map<String, dynamic>? query,
    FuelOperation op = FuelOperation.read,
  }) async {
    final out = <Map<String, dynamic>>[];
    String? cursor;
    for (var i = 0; i < maxPages; i++) {
      final page = await getPage(path, query: query, cursor: cursor, op: op);
      out.addAll(page.items);
      cursor = page.nextCursor;
      if (cursor == null) break;
    }
    return out;
  }

  Future<dynamic> post(
    String path, {
    Object? body,
    Map<String, String>? headers,
    FuelOperation op = FuelOperation.read,
  }) => _send(
    op,
    () => _dio.post<dynamic>(
      path,
      data: body,
      options: Options(headers: headers),
    ),
  );

  Future<dynamic> put(
    String path, {
    Object? body,
    FuelOperation op = FuelOperation.read,
  }) => _send(op, () => _dio.put<dynamic>(path, data: body));

  Future<dynamic> patch(
    String path, {
    Object? body,
    FuelOperation op = FuelOperation.read,
  }) => _send(op, () => _dio.patch<dynamic>(path, data: body));

  Future<dynamic> delete(
    String path, {
    FuelOperation op = FuelOperation.read,
  }) => _send(op, () => _dio.delete<dynamic>(path));

  /// `multipart/form-data` with one JPEG `file` part plus string fields.
  Future<dynamic> multipart(
    String path, {
    required String filePath,
    required String filename,
    Map<String, String> fields = const {},
    String fileField = 'file',
    String mimeType = 'image/jpeg',
    FuelOperation op = FuelOperation.step,
  }) async {
    final parts = mimeType.split('/');
    final form = FormData();
    form.files.add(
      MapEntry(
        fileField,
        await MultipartFile.fromFile(
          filePath,
          filename: filename,
          contentType: DioMediaType(parts[0], parts[1]),
        ),
      ),
    );
    fields.forEach((k, v) => form.fields.add(MapEntry(k, v)));
    return _send(
      op,
      () => _dio.post<dynamic>(
        path,
        data: form,
        options: Options(contentType: 'multipart/form-data'),
      ),
    );
  }

  Future<dynamic> _send(
    FuelOperation op,
    Future<Response<dynamic>> Function() call,
  ) async {
    try {
      final response = await call();
      return unwrap(response.data, op: op);
    } on DioException catch (e) {
      throw FuelErrorMapper.fromDio(e, op: op);
    }
  }

  /// `{ success, data }` → `data` (nested maps copied with `Map.from`).
  static dynamic unwrap(dynamic body, {FuelOperation op = FuelOperation.read}) {
    if (body is Map && body.containsKey('success')) {
      if (body['success'] == false) {
        throw FuelErrorMapper.fromResponse(
          body['statusCode'] is int ? body['statusCode'] as int : null,
          body,
          op: op,
        );
      }
      return _deepCopy(body['data']);
    }
    return _deepCopy(body);
  }

  static dynamic _deepCopy(dynamic v) {
    if (v is Map) {
      return readMap(v)!.map((k, val) => MapEntry(k, _deepCopy(val)));
    }
    if (v is List) return v.map(_deepCopy).toList();
    return v;
  }
}

/// One page of a paged list (API.md §1): the rows and the cursor of the next
/// page, `null` on the last one.
class FuelPage {
  const FuelPage(this.items, this.nextCursor);

  final List<Map<String, dynamic>> items;
  final String? nextCursor;
}
