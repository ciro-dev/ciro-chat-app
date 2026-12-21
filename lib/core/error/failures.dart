import 'package:dio/dio.dart';
import 'package:equatable/equatable.dart';

abstract class Failure extends Equatable {
  final String message;
  const Failure(this.message);

  @override
  List<Object?> get props => [message];
}

class ServerFailure extends Failure {
  /// Machine-readable backend `error` value (e.g. `INSUFFICIENT_FUNDS`), when
  /// the response carried the `{ success: false, error, message }` envelope.
  final String? code;
  final int? statusCode;

  /// The envelope's optional `data` object (e.g. `{ pending }` on
  /// `REQUEST_ALREADY_PENDING`, `{ request }` on `REQUEST_ALREADY_RESOLVED`).
  final Map<String, dynamic>? data;

  const ServerFailure(super.failurMsg, {this.code, this.statusCode, this.data});

  @override
  List<Object?> get props => [message, code, statusCode, data];

  factory ServerFailure.fromDioException(DioException dioException) {
    // Ensure dioException.message is not null before using the null check operator
    final message = dioException.message ?? 'Unknown error';

    switch (dioException.type) {
      case DioExceptionType.connectionTimeout:
        return ServerFailure('Connection Timeout, please try again later');

      case DioExceptionType.sendTimeout:
        return ServerFailure('Send Timeout, please try again later');

      case DioExceptionType.receiveTimeout:
        return ServerFailure('Receive Timeout, please try again later');

      case DioExceptionType.badCertificate:
        return ServerFailure('Something happened, please try again later');

      case DioExceptionType.badResponse:
        return ServerFailure.fromResponse(
          dioException.response?.statusCode,
          dioException.response,
        );

      case DioExceptionType.cancel:
        return ServerFailure('Request was cancelled');

      case DioExceptionType.connectionError:
        return ServerFailure('Connection Error, please try again later');

      case DioExceptionType.unknown:
        if (message.contains('SocketException')) {
          return ServerFailure('No Internet Connection');
        }
        return ServerFailure('There was an Error, please try again later');
    }
  }

  factory ServerFailure.fromResponse(int? statusCode, dynamic response) {
    final dynamic responseData = response is Response
        ? response.data
        : response;
    final code = _errorCodeOf(responseData);

    if (statusCode == 400 || statusCode == 401 || statusCode == 403) {
      String? message;
      if (responseData is Map) {
        final dynamic raw =
            responseData['message'] ??
            (responseData['error'] is Map
                ? responseData['error']['message']
                : null);
        if (raw is String) {
          message = raw;
        } else if (raw is List) {
          message = raw.map((e) => e.toString()).join('\n');
        }
      }
      return ServerFailure(
        message ?? 'Unknown error',
        code: code,
        statusCode: statusCode,
        data: _dataOf(responseData),
      );
    } else if (statusCode == 404) {
      return ServerFailure(
        'Error 404: Your request not Found',
        code: code,
        statusCode: statusCode,
        data: _dataOf(responseData),
      );
    } else {
      return ServerFailure(
        'There was an Error, please try again later',
        code: code,
        statusCode: statusCode,
        data: _dataOf(responseData),
      );
    }
  }

  static Map<String, dynamic>? _dataOf(dynamic responseData) {
    if (responseData is! Map) return null;
    final data = responseData['data'];
    return data is Map ? Map<String, dynamic>.from(data) : null;
  }

  static String? _errorCodeOf(dynamic responseData) {
    if (responseData is! Map) return null;
    final error = responseData['error'];
    if (error is String && error.isNotEmpty) return error;
    return null;
  }
}

class VerificationFailure extends Failure {
  final String email;

  const VerificationFailure(this.email) : super('');
}

class DatabaseFailure extends Failure {
  const DatabaseFailure(super.message);
}

class CacheFailure extends Failure {
  const CacheFailure(super.message);
}

class NetworkFailure extends Failure {
  const NetworkFailure([super.message = 'No Internet Connection']);
}

class AuthFailure extends Failure {
  const AuthFailure(super.message);
}

class ScreenShareDeniedFailure extends Failure {
  const ScreenShareDeniedFailure([
    super.message = 'Screen-share permission denied',
  ]);
}

class SocketFailure extends Failure {
  const SocketFailure([super.message = 'Socket disconnected']);
}

/// v4 (FR-069): a 429 from the backend's per-user daily report cap — kept
/// distinct from [ServerFailure] so the UI can show a specific "try again
/// tomorrow" notice instead of the generic failure message.
class RateLimitedFailure extends Failure {
  const RateLimitedFailure([super.message = 'Rate limited']);
}
