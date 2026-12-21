import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/network/dio_client.dart';
import '../models/json_read.dart';

/// Thrown by [AllowanceApi]; repositories turn it into `Left(failure)`.
class AllowanceApiException implements Exception {
  final ServerFailure failure;

  const AllowanceApiException(this.failure);

  @override
  String toString() =>
      'AllowanceApiException(${failure.code ?? failure.message})';
}

/// Shared HTTP helper for the allowance remote data sources. It uses the app's
/// [DioClient] (base URL `AppConstants.apiBaseUrl`, bearer token, refresh on
/// 401), unwraps the `{ success, data }` envelope and maps failures to
/// [ServerFailure] with the backend `error` code (or `OFFLINE`).
@lazySingleton
class AllowanceApi {
  AllowanceApi(this._client);

  final DioClient _client;

  static const String offlineCode = 'OFFLINE';
  static const String rateLimitedCode = 'RATE_LIMITED';

  Dio get _dio => _client.dio;

  Future<dynamic> get(
    String path, {
    Map<String, dynamic>? query,
    Map<String, String>? headers,
  }) => _send(
    () => _dio.get<dynamic>(
      path,
      queryParameters: query,
      options: Options(headers: headers),
    ),
  );

  Future<dynamic> post(
    String path, {
    Object? body,
    Map<String, String>? headers,
  }) => _send(
    () => _dio.post<dynamic>(
      path,
      data: body,
      options: Options(headers: headers),
    ),
  );

  Future<dynamic> put(
    String path, {
    Object? body,
    Map<String, String>? headers,
  }) => _send(
    () => _dio.put<dynamic>(
      path,
      data: body,
      options: Options(headers: headers),
    ),
  );

  Future<dynamic> delete(String path, {Map<String, String>? headers}) => _send(
    () => _dio.delete<dynamic>(path, options: Options(headers: headers)),
  );

  /// Reads a JSON object payload, throwing a generic failure otherwise.
  static Map<String, dynamic> requireMap(dynamic data) {
    final map = readMap(data);
    if (map == null) {
      throw AllowanceApiException(ServerFailure('Unexpected response'));
    }
    return map;
  }

  Future<dynamic> _send(Future<Response<dynamic>> Function() call) async {
    try {
      final response = await call();
      return unwrap(response.data);
    } on DioException catch (e) {
      throw AllowanceApiException(mapDioException(e));
    }
  }

  @visibleForTesting
  static dynamic unwrap(dynamic body) {
    if (body is Map && body.containsKey('success')) {
      if (body['success'] == false) {
        throw AllowanceApiException(
          ServerFailure.fromResponse(readIntOrNull(body['statusCode']), body),
        );
      }
      return body['data'];
    }
    return body;
  }

  @visibleForTesting
  static ServerFailure mapDioException(DioException e) {
    switch (e.type) {
      case DioExceptionType.connectionError:
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return ServerFailure('No Internet Connection', code: offlineCode);
      case DioExceptionType.unknown:
        if (e.error is SocketException) {
          return ServerFailure('No Internet Connection', code: offlineCode);
        }
        return ServerFailure('Unknown error');
      case DioExceptionType.badResponse:
        final status = e.response?.statusCode;
        final failure = ServerFailure.fromResponse(status, e.response);
        if (failure.code == null && status == 429) {
          return ServerFailure(
            failure.message,
            code: rateLimitedCode,
            statusCode: status,
          );
        }
        return failure;
      case DioExceptionType.badCertificate:
      case DioExceptionType.cancel:
        return ServerFailure.fromDioException(e);
    }
  }
}
