import 'dart:async';

import 'package:ciro_chat_app/firebase_options.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:media_kit/media_kit.dart';
import 'core/di/injection.dart';
import 'core/utils/release_logging.dart';
import 'core/utils/secure_storage_config.dart';
import 'core/network/socket_service.dart';
import 'core/services/background_delivery.dart';
import 'core/services/callkit_service.dart';
import 'core/services/token_refresh_service.dart';
import 'core/error/revocation_exception.dart';
import 'core/routing/app_router.dart';
import 'core/bloc/app_bloc_observer.dart';
import 'core/network/dio_client.dart';
import 'features/auth/presentation/bloc/auth_cubit.dart';
import 'features/chat/presentation/bloc/chat_cubit.dart';
import 'features/payment/presentation/bloc/apple_purchases.dart';
import 'features/chat/presentation/widgets/call_overlay.dart';
import 'features/status/presentation/bloc/status_cubit.dart';
import 'features/video_call/presentation/bloc/call_cubit.dart';
import 'features/call_recording/presentation/bloc/call_recording_cubit.dart';
import 'features/map/presentation/bloc/map_cubit.dart';
import 'package:ciro_chat_app/features/profile/presentation/bloc/profile_cubit.dart';

import 'package:flutter_native_splash/flutter_native_splash.dart';

void main() async {
  silenceLogsInRelease();
  WidgetsBinding widgetsBinding = WidgetsFlutterBinding.ensureInitialized();
  FlutterNativeSplash.preserve(widgetsBinding: widgetsBinding);
  MediaKit.ensureInitialized();
  await EasyLocalization.ensureInitialized();
  await dotenv.load(fileName: '.env');
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  Bloc.observer = const AppBlocObserver();

  await migrateSecureStorageAccessibility();
  await configureDependencies();
  await getIt<CallKitService>().endAllCalls();

  // The FCM background handler is registered in PushNotificationService.init()
  // (FCM keeps only the last registration). This lets it see the app is up.
  registerMainIsolatePort();

  // Network revocation fallback: run the full V-A logout teardown (resets
  // cubits, disconnects socket, unregisters push, wipes local data, clears
  // tokens). The AuthCubit emits Unauthenticated, which the router's refresh
  // stream picks up and routes to the auth screen — no manual navigation
  // needed. Guarded against re-entrancy because logOut() is idempotent on
  // already-cleared state.
  globalOnUnauthorizedRedirect = ({String? reason}) async {
    final authCubit = getIt<AuthCubit>();
    if (authCubit.state is Unauthenticated) return;
    await authCubit.logOut();
    _showWhySignedOut(reason);
  };

  runApp(
    EasyLocalization(
      supportedLocales: const [Locale('en'), Locale('ar')],
      path: 'assets/translations',
      fallbackLocale: const Locale('en'),
      startLocale: const Locale('en'),
      child: const MainApp(),
    ),
  );
}

/// Shown when the server signs this phone out for a [reason] that the user has
/// to know.
void _showWhySignedOut(String? reason) {
  final text = switch (reason) {
    'phone_changed' => 'profile_phone_changed_elsewhere',
    'banned' => 'auth_account_banned',
    'account_deleted' => 'delete_account.deleted',
    _ => null,
  };
  final context = globalNavigatorKey.currentContext;
  if (text == null || context == null) return;
  // The same reason can come twice, from the socket and from a request.
  ScaffoldMessenger.maybeOf(context)
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(content: Text(text.tr()), duration: const Duration(seconds: 6)),
    );
}

class MainApp extends StatefulWidget {
  const MainApp({super.key});

  @override
  State<MainApp> createState() => _MainAppState();
}

class _MainAppState extends State<MainApp> with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // From the start: an Apple purchase that was interrupted comes back now.
    getIt<ApplePurchases>().start();
    // A call that ends while the app is in the background kept the socket
    // up; start the grace period now that nothing needs it.
    _callStateSub = getIt<CallCubit>().stream.listen((callState) {
      if ((callState is CallIdle || callState is CallEnded) &&
          WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        _scheduleBackgroundDisconnect();
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _backgroundDisconnectTimer?.cancel();
    _callStateSub?.cancel();
    super.dispose();
  }

  /// How long the socket stays up after the app leaves the foreground. Covers
  /// app switches and system pickers (camera, files) without the other side
  /// seeing us go offline or a call dropping.
  static const _backgroundGrace = Duration(seconds: 60);

  Timer? _backgroundDisconnectTimer;
  StreamSubscription<CallState>? _callStateSub;

  /// Set when the background timer paused location updates, so resume only
  /// restarts what it stopped.
  bool _pausedForBackground = false;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Not on `inactive`: the notification shade, Face ID and permission
    // dialogs fire it while the chat stays on screen, and the messages that
    // arrive meanwhile would never be marked read.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached ||
        state == AppLifecycleState.hidden) {
      getIt<ChatCubit>().suspendDeliberateOpen();
      // The socket stays up during the grace period below; this makes the
      // server push the messages that arrive meanwhile.
      getIt<SocketService>().setAppForeground(false);
    } else if (state == AppLifecycleState.resumed) {
      getIt<SocketService>().setAppForeground(true);
    }

    // T031: Do NOT stop screen share on paused/inactive — iOS Broadcast Extension
    // and Android foreground service keep running while the app is backgrounded.
    // Only the OS-level stop path (LocalTrackUnpublishedEvent) handles teardown.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      _scheduleBackgroundDisconnect();
    } else if (state == AppLifecycleState.resumed) {
      _backgroundDisconnectTimer?.cancel();
      _backgroundDisconnectTimer = null;
      getIt<ChatCubit>().resumeDeliberateOpen().ignore();
      _reconnectOnResume().ignore();
    }
  }

  void _scheduleBackgroundDisconnect() {
    if (_backgroundDisconnectTimer?.isActive ?? false) return;
    _backgroundDisconnectTimer = Timer(
      _backgroundGrace,
      _disconnectIfStillBackgrounded,
    );
  }

  void _disconnectIfStillBackgrounded() {
    _backgroundDisconnectTimer = null;
    if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
      return;
    }
    final mapCubit = getIt<MapCubit>();
    if (mapCubit.state.isSharing) {
      // 018-snap-map-realtime: keep the socket (and the geolocator stream,
      // via its background-capable foreground service/iOS background
      // mode) alive while actively sharing — otherwise shareLocation
      // events have nowhere to go even if GPS keeps producing them.
      return;
    }
    final callState = getIt<CallCubit>().state;
    if (callState is! CallIdle && callState is! CallEnded) {
      // A ringing or active call needs the socket for its signaling. The
      // timer starts again when the call ends (see initState).
      return;
    }
    getIt<SocketService>().disconnect();
    // FR-031: stop the geolocator stream while backgrounded when NOT
    // actively sharing — independent of the socket, since GPS keeps
    // running otherwise and drains battery for no visible benefit.
    mapCubit.pauseSharingForBackground();
    _pausedForBackground = true;
  }

  Future<void> _reconnectOnResume() async {
    final socket = getIt<SocketService>();
    if (!socket.isConnected) {
      try {
        // The stored token may have expired while the app was away;
        // connecting with it would fail with `jwt expired` first.
        final token = await getIt<TokenRefreshService>().getValidAccessToken();
        if (token != null &&
            token.isNotEmpty &&
            WidgetsBinding.instance.lifecycleState ==
                AppLifecycleState.resumed &&
            !socket.isConnected) {
          socket.connect(token);
        }
      } on RevocationException catch (revoked) {
        debugPrint('[MainApp] Session revoked on resume: $revoked');
        globalOnUnauthorizedRedirect?.call();
        return;
      } catch (e) {
        debugPrint('[MainApp] Reconnect on resume failed: $e');
      }
    }
    if (_pausedForBackground) {
      _pausedForBackground = false;
      getIt<MapCubit>().resumeSharingForForeground();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ScreenUtilInit(
      designSize: const Size(390, 844),
      minTextAdapt: true,
      splitScreenMode: true,
      builder: (screenUtilContext, child) {
        return MultiBlocProvider(
          providers: [
            BlocProvider<ChatCubit>(create: (_) => getIt<ChatCubit>()),
            BlocProvider<CallCubit>(create: (_) => getIt<CallCubit>()),
            BlocProvider<CallRecordingCubit>(
              create: (_) => getIt<CallRecordingCubit>(),
            ),
            BlocProvider<StatusCubit>(
              create: (_) => getIt<StatusCubit>()..loadRecentStatuses(),
            ),
            BlocProvider<MapCubit>(create: (_) => getIt<MapCubit>()),
            BlocProvider<ProfileCubit>(create: (_) => getIt<ProfileCubit>()),
          ],
          // CallOverlay centralizes all call navigation via GoRouter so the
          // chat back-stack is preserved across incoming and outgoing calls.
          child: CallOverlay(
            child: MaterialApp.router(
              title: 'CiroChat',
              localizationsDelegates: context.localizationDelegates,
              supportedLocales: context.supportedLocales,
              locale: context.locale,
              // RTL support: Arabic uses RTL layout direction, which Flutter
              // automatically derives from the locale via MaterialLocalizations.
              // No explicit textDirection needed — Material handles it.
              theme: ThemeData.dark(useMaterial3: true),
              routerConfig: appRouter,
              debugShowCheckedModeBanner: false,
            ),
          ),
        );
      },
    );
  }
}
