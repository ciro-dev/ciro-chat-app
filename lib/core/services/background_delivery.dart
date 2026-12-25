import 'dart:isolate';
import 'dart:ui';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../../features/auth/data/datasources/auth_local_data_source.dart';
import '../theme/app_constants.dart';
import '../utils/secure_storage_config.dart';
import 'token_refresh_service.dart';

/// Name the main isolate registers under, so a push handler in the
/// background isolate can tell whether the app is still running.
const String _mainIsolatePortName = 'ciro_main_isolate';

ReceivePort? _mainIsolatePort;

/// Called once from `main()`. Lets [ackDeliveredInBackground] see that the
/// main isolate is alive and may be refreshing tokens itself.
void registerMainIsolatePort() {
  _mainIsolatePort ??= ReceivePort();
  IsolateNameServer.removePortNameMapping(_mainIsolatePortName);
  IsolateNameServer.registerPortWithName(
    _mainIsolatePort!.sendPort,
    _mainIsolatePortName,
  );
}

/// Whether the app itself runs, on the screen or in the background.
bool get mainIsolateAlive =>
    IsolateNameServer.lookupPortByName(_mainIsolatePortName) != null;

/// One refresher per background isolate, so concurrent pushes share one
/// refresh through its single-flight completer.
TokenRefreshService? _backgroundRefresher;

/// Tells the server a chat message reached this device while the app was in
/// the background or closed, so the sender sees "delivered" before the app
/// opens. Runs in the FCM background isolate: no `getIt`, no UI.
///
/// Best effort. Any failure is swallowed; the reconnect sync in `ChatCubit`
/// marks the message delivered later anyway.
Future<void> ackDeliveredInBackground(Map<String, dynamic> data) async {
  final chatRoomId = data['chatRoomId']?.toString() ?? '';
  final clientMessageId = data['clientMessageId']?.toString() ?? '';
  if (chatRoomId.isEmpty || clientMessageId.isEmpty) return;

  await _postInBackground('/chat/messages/delivered', {
    'chatRoomId': chatRoomId,
    'clientMessageId': clientMessageId,
  });
}

/// Tells the server that the user declined [callId] while the app was closed,
/// so the caller does not go on hearing it ring. Best effort.
Future<void> declineCallInBackground(String callId) =>
    _postInBackground('/chat/calls/decline', {'callId': callId});

Future<void> _postInBackground(String path, Map<String, dynamic> data) async {
  try {
    final token = await backgroundAccessToken();
    if (token == null) return;
    await Dio(BaseOptions(baseUrl: AppConstants.apiBaseUrl)).post(
      path,
      data: data,
      options: Options(headers: {'Authorization': 'Bearer $token'}),
    );
  } catch (e) {
    debugPrint('[BackgroundDelivery] $path failed: $e');
  }
}

/// A valid access token for a request from a background isolate, or null.
Future<String?> backgroundAccessToken() async {
  if (!dotenv.isInitialized) await dotenv.load(fileName: '.env');
  return _backgroundToken(
    AuthLocalDataSourceImpl(
      const FlutterSecureStorage(iOptions: kSecureStorageIOSOptions),
    ),
  );
}

/// Refresh tokens rotate, and the server answers the loser of two concurrent
/// refreshes with "Refresh token revoked", which logs the user out. So while
/// the main isolate is alive it alone refreshes: here the stored token is used
/// only if it is still valid. A closed app has no other refresher.
Future<String?> _backgroundToken(AuthLocalDataSource authLocal) async {
  if (mainIsolateAlive) {
    final token = await authLocal.getAccessToken();
    if (token == null || token.isEmpty) return null;
    return TokenRefreshService.hasEnoughLifetime(token) ? token : null;
  }
  final refresher = _backgroundRefresher ??= TokenRefreshService(authLocal);
  // refreshTokens() retries transient failures forever; the OS gives a
  // background handler only a short time.
  return refresher.getValidAccessToken().timeout(_refreshTimeout);
}

const Duration _refreshTimeout = Duration(seconds: 15);
