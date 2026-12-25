import 'dart:convert';

import 'package:flutter/widgets.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/error/revocation_exception.dart';
import '../../../../core/theme/app_constants.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../data/datasources/auth_local_data_source.dart';

import '../../../chat/presentation/bloc/chat_cubit.dart';
import '../../../map/presentation/bloc/map_cubit.dart';
import '../../../video_call/presentation/bloc/call_cubit.dart';
import '../../../call_recording/presentation/bloc/call_recording_cubit.dart';
import '../../../chat/data/datasources/chat_local_data_source.dart';
import '../../../family_allowance/data/datasources/allowance_local_data_source.dart';
import '../../../family_allowance/data/realtime/allowance_realtime_sync.dart';
import '../../../ciro_fuel/data/datasources/fuel_local_data_source.dart';
import '../../../profile/data/models/user_profile_model.dart';
import '../../../profile/presentation/bloc/profile_cubit.dart';
import '../../../reels/presentation/bloc/reels_feed_bloc.dart';
import '../../../reels/presentation/bloc/reels_interaction_cubit.dart';
import '../../../../core/network/socket_service.dart';
import '../../../../core/services/notification_action_service.dart';
import '../../../../core/services/watch_session_service.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/services/push_notification_service.dart';
import '../../../../core/services/token_refresh_service.dart';

part 'auth_state.dart';

@lazySingleton
class AuthCubit extends Cubit<AuthState> {
  final AuthRepository _repository;
  final AuthLocalDataSource _localDataSource;
  final FuelLocalDataSource _fuelLocalDataSource;

  AuthCubit(this._repository, this._localDataSource, this._fuelLocalDataSource)
    : super(const AuthInitial());

  /// The longest wait for the network at the start. Without internet the token
  /// refresh goes on until it succeeds, and the chats on this phone can be read
  /// meanwhile.
  static const startLimit = Duration(seconds: 5);

  Future<bool> verifyAuthStatus() async {
    emit(const AuthLoading());

    final result = await _repository.checkAuthStatus();

    await result.fold((failure) async => emit(AuthError(failure)), (
      isAuthenticated,
    ) async {
      if (isAuthenticated) {
        // Proactively refresh the access token if it is close to expiry so the
        // socket connects with a fresh JWT and avoids an immediate reconnect cycle.
        final refresh = _proactiveTokenRefreshIfNeeded();
        var slow = false;
        final signedIn = await refresh.timeout(
          startLimit,
          onTimeout: () => slow = true,
        );
        if (!signedIn) {
          await logOut();
          return;
        }
        if (!slow) await _startSession();
        emit(const Authenticated());
        if (slow) _startSessionAfter(refresh).ignore();
      } else {
        getIt<SocketService>().disconnect();
        emit(const Unauthenticated());
      }
    });

    return state is Authenticated;
  }

  /// Connects and loads everything that needs a valid access token.
  Future<void> _startSession({bool connect = true}) async {
    final token = await _localDataSource.getAccessToken() ?? '';
    if (token.isEmpty) return;
    if (connect) {
      getIt<SocketService>().connect(token);
      debugPrint('[AuthCubit] Socket connected on app start');
    }

    getIt<ChatCubit>().silentSyncContacts().ignore();
    getIt<PushNotificationService>().init().ignore();
    getIt<ProfileCubit>().load().ignore();
    getIt<MapCubit>().refreshSession().ignore();
    _startMoneyFeatures();
  }

  /// The rest of the start, when the app opened before [refresh] was done.
  Future<void> _startSessionAfter(Future<bool> refresh) async {
    final signedIn = await refresh;
    // The user signed out meanwhile.
    if (state is! Authenticated) return;
    if (!signedIn) return logOut();
    // In the background no socket may start: main.dart opens it on return.
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    await _startSession(
      connect: lifecycle == null || lifecycle == AppLifecycleState.resumed,
    );
  }

  /// The current user's display name. `Authenticated.userData` is only ever
  /// populated by the fresh-login path (`verifyOtp`) — the far more common
  /// app-restart path (`verifyAuthStatus`) emits a bare `Authenticated()`
  /// with no userData at all, so anything reading `state.userData` directly
  /// (e.g. a status draft's author name) sees null on every normal reopen,
  /// not just right after a fresh login. The stored profile has the current
  /// name. Until it is loaded once, the access token's `name` claim is the
  /// fallback: it is re-issued from the DB on every login/refresh (see backend
  /// generateAuthResponse), so it can lag behind a rename.
  Future<String?> getCurrentUserName() async {
    final currentState = state;
    if (currentState is Authenticated) {
      final fromState = currentState.userData?['name'] as String?;
      if (fromState != null && fromState.isNotEmpty) return fromState;
    }
    final profile = UserProfileModel.tryDecode(
      await _localDataSource.getUserProfile(),
    );
    if (profile != null && profile.name.isNotEmpty) return profile.name;
    final token = await _localDataSource.getAccessToken();
    if (token == null || token.isEmpty) return null;
    return _decodeJwtPayload(token)['name'] as String?;
  }

  /// Decodes the JWT payload without verifying the signature.
  Map<String, dynamic> _decodeJwtPayload(String token) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return {};
      final padded = base64Url.normalize(parts[1]);
      return json.decode(utf8.decode(base64Url.decode(padded)))
          as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  /// Refreshes the access token if it expires within 5 minutes. False when the
  /// server ended this login.
  Future<bool> _proactiveTokenRefreshIfNeeded() async {
    try {
      final accessToken = await _localDataSource.getAccessToken() ?? '';
      if (accessToken.isEmpty) return true;

      final payload = _decodeJwtPayload(accessToken);
      final exp = payload['exp'] as int?;
      if (exp == null) return true;

      final expiresAt = DateTime.fromMillisecondsSinceEpoch(
        exp * 1000,
        isUtc: true,
      );
      final remaining = expiresAt.difference(DateTime.now().toUtc());
      if (remaining > const Duration(minutes: 5)) return true;

      debugPrint(
        '[AuthCubit] Access token expires in ${remaining.inSeconds}s — proactive refresh',
      );

      await getIt<TokenRefreshService>().refreshTokens();
      debugPrint('[AuthCubit] Proactive token refresh successful');
    } on RevocationException catch (revoked) {
      debugPrint('[AuthCubit] Proactive refresh detected revocation: $revoked');
      return false;
    } catch (e) {
      // Non-fatal: the next real request will trigger another refresh via
      // DioClient. Do NOT delete tokens here.
      debugPrint('[AuthCubit] Proactive token refresh failed (non-fatal): $e');
    }
    return true;
  }

  Future<void> submitPhoneNumber(String phone) async {
    emit(const AuthLoading());
    final result = await _repository.sendOtp(phone);

    await result.fold(
      (failure) async => emit(AuthError(failure)),
      (_) async => emit(const Unauthenticated()),
    );
  }

  Future<void> submitOtp(String phone, String code) async {
    emit(const AuthLoading());
    final result = await _repository.verifyOtp(phone, code);

    await result.fold((failure) async => emit(AuthError(failure)), (
      response,
    ) async {
      final freshToken = await _localDataSource.getAccessToken() ?? '';

      if (freshToken.isNotEmpty) {
        getIt<SocketService>().connect(freshToken);
        debugPrint('[AuthCubit] Socket connected after OTP verification');
        getIt<ChatCubit>().silentSyncContacts().ignore();
        getIt<PushNotificationService>().init().ignore();
        getIt<ProfileCubit>().load().ignore();
        getIt<MapCubit>().refreshSession().ignore();
        _startMoneyFeatures();
      }

      emit(Authenticated(userData: response));
    });
  }

  /// Moves this phone to the session that a phone-number change created.
  /// [response] is the answer of `/auth/change-phone/verify`; its tokens and
  /// the new number are already stored. [pushTokenKept] is false when the
  /// request named no push token, so the server deleted this phone's.
  Future<void> onPhoneChanged(
    Map<String, dynamic> response, {
    required bool pushTokenKept,
  }) async {
    // The open socket still identifies the user by the old number.
    final token = await _localDataSource.getAccessToken() ?? '';
    getIt<SocketService>()
      ..disconnect()
      ..connect(token);
    if (!pushTokenKept) {
      getIt<PushNotificationService>().reregisterToken().ignore();
    }
    // Group admin rights and "who is the other side of this chat" compare
    // phone numbers, so the chat needs the new one before it reloads rooms.
    await getIt<ChatCubit>().refreshCurrentUser();
    emit(Authenticated(userData: response));
    getIt<ProfileCubit>().load().ignore();
  }

  Future<void>? _loggingOut;

  void _startMoneyFeatures() {
    if (!AppConstants.moneyFeatures) return;
    getIt<AllowanceRealtimeSync>().start();
    getIt<NotificationActionService>().start().ignore();
  }

  /// Signs out and removes everything of this account from the phone. A call
  /// that comes while it runs shares that run: the server can end a session
  /// with a socket event and an error answer at the same moment.
  Future<void> logOut() =>
      _loggingOut ??= _logOut().whenComplete(() => _loggingOut = null);

  Future<void> _logOut() async {
    emit(const AuthLoading());
    try {
      // 1. Reset UI & Streams first — stop recording before DB is wiped
      final recCubit = getIt<CallRecordingCubit>();
      if (recCubit.state is RecordingActive) await recCubit.stop();
      getIt<ChatCubit>().reset();
      getIt<CallCubit>().reset();
      getIt<ProfileCubit>().reset();
      await getIt<MapCubit>().reset();
      // 021-reels-video-feed: disposes the player pool (constitution V) and
      // clears likes/comments/shares/follows so the next login starts blank.
      getIt<ReelsFeedBloc>().resetForLogout();
      getIt<ReelsInteractionCubit>().reset();

      // 2. Disconnect Network & unregister push
      getIt<AllowanceRealtimeSync>().stop();
      getIt<NotificationActionService>().stop();
      getIt<SocketService>().disconnect();
      await getIt<PushNotificationService>().dispose();
      // V-A step 5 (constitution 1.4.0): revokes the watch session and clears
      // the watch. It needs the access token, so it runs before the local
      // data and the credentials are wiped. It never throws.
      // Guarded as well: a bug here must never stop the data wipe below.
      try {
        await getIt<WatchSessionService>().revokeAndClear();
      } catch (e) {
        debugPrint(
          '[AuthCubit] watch revokeAndClear failed (continuing logout): $e',
        );
      }

      // 3. Nuke Local Database
      await getIt<ChatLocalDataSource>().clearAllData();
      // V-A step 7 (constitution 1.4.0): empties the allowance cache and
      // pushes empty values to its streams, which resets FamilyRoleCubit.
      await getIt<AllowanceLocalDataSource>().clearAll();
      // V-A step 8 (constitution 1.6.0): empties the Ciro Fuel cache, the
      // evidence images and the temp evidence files. Streams stay open.
      await _fuelLocalDataSource.clearAll();
      debugPrint('[AuthCubit] fuel cache cleared');

      // 4. Clear Secure Storage Credentials
      final result = await _repository.logout();

      await result.fold(
        (failure) async => emit(AuthError(failure)),
        (_) async => emit(const Unauthenticated()),
      );
    } catch (e) {
      emit(AuthError(ServerFailure(e.toString())));
    }
  }
}
