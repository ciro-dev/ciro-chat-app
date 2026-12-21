import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:injectable/injectable.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/auth/data/datasources/auth_local_data_source.dart';
import '../../features/family_allowance/data/datasources/allowance_local_data_source.dart';
import '../../features/family_allowance/domain/entities/family_role.dart';
import '../network/dio_client.dart';
import '../theme/app_constants.dart';

/// The two tokens of a watch device session (`POST /auth/device-sessions`).
class WatchSessionTokens extends Equatable {
  final String accessToken;
  final String refreshToken;

  const WatchSessionTokens({
    required this.accessToken,
    required this.refreshToken,
  });

  @override
  List<Object?> get props => [accessToken, refreshToken];
}

/// The two backend calls the watch handoff needs.
abstract class WatchSessionApi {
  /// Mints (and replaces) the child's watch session.
  Future<WatchSessionTokens> createWatchSession();

  /// `DELETE /auth/device-sessions/watch`: idempotent.
  Future<void> revokeWatchSession();
}

@LazySingleton(as: WatchSessionApi)
class DioWatchSessionApi implements WatchSessionApi {
  DioWatchSessionApi(this._client);

  final DioClient _client;

  @override
  Future<WatchSessionTokens> createWatchSession() async {
    final response = await _client.dio.post<dynamic>(
      '/auth/device-sessions',
      data: {'deviceType': 'watch'},
    );
    var body = response.data;
    if (body is Map && body['success'] != null && body['data'] is Map)
      body = body['data'];
    if (body is! Map)
      throw const FormatException('device-sessions: unexpected response');
    final map = Map<String, dynamic>.from(body);
    final access = map['accessToken']?.toString() ?? '';
    final refresh = map['refreshToken']?.toString() ?? '';
    if (access.isEmpty || refresh.isEmpty) {
      throw const FormatException('device-sessions: missing tokens');
    }
    return WatchSessionTokens(accessToken: access, refreshToken: refresh);
  }

  @override
  Future<void> revokeWatchSession() async {
    await _client.dio.delete<dynamic>('/auth/device-sessions/watch');
  }
}

/// What the iPhone knows about the paired watch (`getState`).
class WatchState extends Equatable {
  final bool isSupported;
  final bool isPaired;
  final bool isWatchAppInstalled;
  final bool isReachable;

  /// The watch asked for tokens while the Flutter engine was not listening.
  final bool pendingTokenRequest;

  const WatchState({
    this.isSupported = false,
    this.isPaired = false,
    this.isWatchAppInstalled = false,
    this.isReachable = false,
    this.pendingTokenRequest = false,
  });

  static const WatchState unsupported = WatchState();

  bool get canReceiveTokens => isSupported && isPaired && isWatchAppInstalled;

  /// Maps arrive from the native side as `Map<Object?, Object?>`.
  factory WatchState.fromChannel(Object? value) {
    if (value is! Map) return unsupported;
    final map = Map<String, dynamic>.from(value);
    bool flag(String key) => map[key] == true;
    return WatchState(
      isSupported: flag('isSupported'),
      isPaired: flag('isPaired'),
      isWatchAppInstalled: flag('isWatchAppInstalled'),
      isReachable: flag('isReachable'),
      pendingTokenRequest: flag('pendingTokenRequest'),
    );
  }

  @override
  List<Object?> get props => [
    isSupported,
    isPaired,
    isWatchAppInstalled,
    isReachable,
    pendingTokenRequest,
  ];
}

/// iPhone ⇄ Apple Watch handoff (research R8, contracts/watch-connectivity.md).
///
/// The watch keeps its own device session: the phone mints it for a linked
/// child and hands the tokens over WatchConnectivity, and the watch refreshes
/// them itself. Android has no watch, so every call is a no-op there (the
/// native channel is missing or answers `isSupported: false`).
@lazySingleton
class WatchSessionService {
  WatchSessionService(this._api, this._auth, this._allowance);

  final WatchSessionApi _api;
  final AuthLocalDataSource _auth;
  final AllowanceLocalDataSource _allowance;

  static const String channelName = 'ciro/watch_session';

  /// SharedPreferences key: a flag, not a credential (constitution III).
  static const String mintedAtKey = 'watchSessionMintedAt';

  static const Duration revokeTimeout = Duration(seconds: 3);

  static const MethodChannel _channel = MethodChannel(channelName);

  bool _attached = false;
  Future<void>? _minting;

  /// Starts listening to the native side. Idempotent; called once auth is
  /// verified. Also answers a token request the watch made earlier.
  Future<void> attach() async {
    if (!_attached) {
      _attached = true;
      _channel.setMethodCallHandler(handleNativeCall);
    }
    final state = await getState();
    if (state.pendingTokenRequest) await _onWatchRequestedTokens();
  }

  void detach() {
    if (!_attached) return;
    _attached = false;
    _channel.setMethodCallHandler(null);
  }

  Future<WatchState> getState() async {
    try {
      return WatchState.fromChannel(
        await _channel.invokeMethod<Object?>('getState'),
      );
    } on MissingPluginException {
      return WatchState.unsupported;
    } on PlatformException catch (e) {
      debugPrint('[WatchSession] getState failed: ${e.code}');
      return WatchState.unsupported;
    }
  }

  /// Native → Dart: `onWatchRequestedTokens` and `onWatchStateChanged`.
  @visibleForTesting
  Future<Object?> handleNativeCall(MethodCall call) async {
    switch (call.method) {
      case 'onWatchRequestedTokens':
        await _onWatchRequestedTokens();
      case 'onWatchStateChanged':
        final state = WatchState.fromChannel(call.arguments);
        if (state.canReceiveTokens) await ensureWatchSession();
    }
    return null;
  }

  /// The watch lost (or never had) its tokens. A child gets a fresh session;
  /// anyone else gets the watch cleared. Never for `role != child`.
  Future<void> _onWatchRequestedTokens() async {
    if (await _role() != FamilyRole.child) {
      await clear();
      return;
    }
    await ensureWatchSession(force: true);
  }

  /// Mints watch tokens and sends them, when ALL hold: the role is `child`,
  /// a watch with the app is paired, and (unless [force]) no watch session was
  /// minted on this install yet. Failures are logged, never thrown.
  Future<void> ensureWatchSession({bool force = false}) {
    return _minting ??= _ensure(force).whenComplete(() => _minting = null);
  }

  Future<void> _ensure(bool force) async {
    try {
      if (await _role() != FamilyRole.child) return;
      final prefs = await SharedPreferences.getInstance();
      if (!force && prefs.containsKey(mintedAtKey)) return;
      final state = await getState();
      if (!state.canReceiveTokens) return;
      final userId = await _auth.getUserId();
      if (userId == null || userId.isEmpty) return;

      final tokens = await _api.createWatchSession();
      final sent = await _invoke('sendTokens', {
        'accessToken': tokens.accessToken,
        'refreshToken': tokens.refreshToken,
        'userId': userId,
        'apiBaseUrl': AppConstants.apiBaseUrl,
      });
      if (sent == true)
        await prefs.setInt(mintedAtKey, DateTime.now().millisecondsSinceEpoch);
    } catch (e) {
      debugPrint('[WatchSession] ensureWatchSession failed: $e');
    }
  }

  /// Tells the watch app to refresh (optional hint; only while it is reachable).
  Future<void> sendRefreshHint(String childId, int rev) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!prefs.containsKey(mintedAtKey)) return;
      await _invoke('sendRefreshHint', {'childId': childId, 'rev': rev});
    } catch (e) {
      debugPrint('[WatchSession] sendRefreshHint failed: $e');
    }
  }

  /// Wipes the watch and forgets the minted flag. No server call: use it when
  /// the server already revoked the session (unlink).
  Future<void> clear() async {
    try {
      await _invoke('clear');
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(mintedAtKey);
    } catch (e) {
      debugPrint('[WatchSession] clear failed: $e');
    }
  }

  /// Logout step V-A 5 (constitution 1.4.0): best-effort `DELETE` with a 3 s
  /// timeout, then `clear`, then the flag goes. It needs the access token, so
  /// it runs before the credentials are deleted. Never throws.
  Future<void> revokeAndClear() async {
    try {
      await _api.revokeWatchSession().timeout(revokeTimeout);
    } catch (e) {
      debugPrint('[WatchSession] revoke failed (logging out anyway): $e');
    }
    await clear();
  }

  Future<FamilyRole> _role() async {
    try {
      return (await _allowance.getFamilyState()).role;
    } catch (_) {
      return FamilyRole.none;
    }
  }

  Future<Object?> _invoke(String method, [Object? arguments]) async {
    try {
      return await _channel.invokeMethod<Object?>(method, arguments);
    } on MissingPluginException {
      return null;
    }
  }
}
