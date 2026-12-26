import 'package:ciro_chat_app/core/theme/app_constants.dart';
import 'package:ciro_chat_app/core/utils/secure_storage_config.dart';
import 'package:ciro_chat_app/core/utils/url_utils.dart';
import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter/foundation.dart';
import '../../features/auth/data/datasources/auth_local_data_source.dart';
import '../../core/network/socket_service.dart';
import '../../core/di/injection.dart';
import '../error/revocation_exception.dart';
import '../services/token_refresh_service.dart';

// Decoupled global callback to enforce redirect cleanly outside Dio's module graph
// `reason` is the server's, when it gave one (`phone_changed`, ...).
void Function({String? reason})? globalOnUnauthorizedRedirect;

/// The limits for a request that sends a video or another big file. Dio's
/// `sendTimeout` is for the whole file and not for a pause in it, so the normal
/// two minutes stop a 23 MB reel on every connection below 1.5 Mbit/s.
Options bigUploadOptions() => Options(
  sendTimeout: const Duration(minutes: 10),
  receiveTimeout: const Duration(minutes: 5),
);

@lazySingleton
class DioClient {
  final Dio _dio;
  final AuthLocalDataSource _authLocal;

  DioClient(this._authLocal, this._dio) {
    _dio.options = BaseOptions(
      baseUrl: AppConstants.apiBaseUrl,
      connectTimeout: const Duration(seconds: 10),
      receiveTimeout: const Duration(seconds: 60),
      sendTimeout: const Duration(seconds: 120),
      headers: {
        'Content-Type': 'application/json',
        'Accept': 'application/json',
      },
    );

    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          // A full address can point to another website (a picture, a file):
          // the login token goes only to our own server.
          if (!UrlUtils.isOurServer(options.uri)) return handler.next(options);
          // Automatically read the accessToken and attach it to the Authorization header
          final String? accessToken;
          try {
            accessToken = options.data is FormData
                ? await _tokenForUpload()
                : await _authLocal.getAccessToken();
          } on RevocationException catch (revoked) {
            debugPrint('[DioClient] Session revoked: $revoked');
            globalOnUnauthorizedRedirect?.call();
            return handler.reject(
              DioException(requestOptions: options, error: revoked),
            );
          }
          if (accessToken != null && accessToken.isNotEmpty) {
            options.headers['Authorization'] = 'Bearer $accessToken';
          }
          return handler.next(options);
        },
        onError: (DioException e, handler) async {
          // A retried request that fails again is passed on as is. Refreshing
          // again here is what used to loop forever on a 401 the new token
          // can't fix.
          if (e.response?.statusCode == 401 &&
              e.requestOptions.extra[skipRefreshKey] != true &&
              UrlUtils.isOurServer(e.requestOptions.uri)) {
            try {
              final newAccess = await getIt<TokenRefreshService>()
                  .refreshTokens();

              _reconnectSocketIfDropped(newAccess);

              e.requestOptions.headers['Authorization'] = 'Bearer $newAccess';
              e.requestOptions.extra[skipRefreshKey] = true;
              // A form can be sent only once; the first attempt used it up.
              final body = e.requestOptions.data;
              if (body is FormData) e.requestOptions.data = body.clone();
              try {
                final retryResponse = await _dio.fetch(e.requestOptions);
                return handler.resolve(retryResponse);
              } on DioException catch (retryErr) {
                return handler.next(retryErr);
              }
            } on RevocationException catch (revoked) {
              debugPrint('[DioClient] Session revoked: $revoked');
              // Full V-A teardown (including deleteTokens) runs inside
              // globalOnUnauthorizedRedirect → AuthCubit.logOut().
              globalOnUnauthorizedRedirect?.call();
            } catch (refreshErr) {
              // Transient failure path inside the service was exhausted, OR
              // the service threw a non-revocation error. Either way, do NOT
              // delete tokens — let the request fail naturally so the session
              // survives. The next request will trigger another refresh.
              debugPrint(
                '[DioClient] Refresh failed (non-terminal): $refreshErr',
              );
            }
          }
          return handler.next(e);
        },
      ),
    );
  }

  /// A refresh retries for as long as there is no internet.
  static const _uploadRefreshLimit = Duration(seconds: 15);

  /// The token for a request with a file, refreshed first if it is about to
  /// expire. The refresh after a 401 does not work here: the server answers
  /// before it has read the file and closes the connection, so the app sees
  /// "Connection reset by peer" and never the 401.
  Future<String?> _tokenForUpload() async {
    try {
      return await getIt<TokenRefreshService>().getValidAccessToken().timeout(
        _uploadRefreshLimit,
      );
    } on RevocationException {
      rethrow;
    } catch (e) {
      debugPrint('[DioClient] No refresh before the upload: $e');
      return _authLocal.getAccessToken();
    }
  }

  /// Set to true in a request's `extra` and a 401 on it is passed on without
  /// a refresh. A retried request carries it, so it is never refreshed twice.
  static const skipRefreshKey = 'retried';

  /// The token the socket was last reconnected with from here. Concurrent
  /// 401s share one refresh and so one token: only the first reconnects.
  String? _socketReconnectToken;

  /// A connected socket keeps working after its JWT expires, so it is left
  /// alone. A dropped one is reconnected once with the new token.
  void _reconnectSocketIfDropped(String newAccess) {
    if (_socketReconnectToken == newAccess) return;
    _socketReconnectToken = newAccess;
    try {
      if (getIt<SocketService>().reconnectIfDropped(newAccess)) {
        debugPrint('[DioClient] Socket reconnected with new token');
      }
    } catch (socketErr) {
      debugPrint('[DioClient] Socket reconnect failed: $socketErr');
    }
  }

  Dio get dio => _dio;
}

@module
abstract class AppModule {
  @lazySingleton
  Dio get dio => Dio();
}

@module
abstract class StorageModule {
  @lazySingleton
  FlutterSecureStorage get secureStorage =>
      const FlutterSecureStorage(iOptions: kSecureStorageIOSOptions);
}
