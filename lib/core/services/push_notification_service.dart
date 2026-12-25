import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:easy_localization/easy_localization.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:injectable/injectable.dart';
import '../di/injection.dart';
import '../network/dio_client.dart';
import '../routing/app_router.dart'
    show
        AppRouterName,
        appRouter,
        globalNavigatorKey,
        handleInitialNotification,
        navigateToAllowanceNotification,
        navigateToFuelNotification,
        navigateToReelsNotification,
        navigateToStatusReaction;
import '../services/call_push.dart';
import '../services/voip_push.dart';
import '../theme/app_constants.dart';
import '../utils/release_logging.dart';
import 'background_delivery.dart';
import '../../features/chat/presentation/bloc/chat_cubit.dart';
import '../../features/video_call/presentation/bloc/call_cubit.dart';
import '../../features/ciro_fuel/data/realtime/fuel_event_bus.dart';
import '../../features/family_allowance/data/realtime/allowance_realtime_sync.dart';

/// The app's only FCM background handler: FCM keeps just the last one
/// registered, so every background push type goes through here. Runs in a
/// SEPARATE isolate (U1 — FR-VoIP-12), so it MUST bootstrap Firebase before
/// touching any plugin, and uses no DI.
/// - `call`: rings on the phone's own call screen.
/// - `callCancelled`: stops it.
/// - chat message (`clientMessageId` + `chatRoomId`): acks delivered.
@pragma('vm:entry-point')
Future<void> firebaseBackgroundMessageHandler(RemoteMessage message) async {
  silenceLogsInRelease();
  final data = Map<String, dynamic>.from(message.data);
  final isCall = data['type'] == 'call';
  final isCallCancelled = data['type'] == 'callCancelled';
  final isChatMessage =
      (data['clientMessageId']?.toString() ?? '').isNotEmpty &&
      (data['chatRoomId']?.toString() ?? '').isNotEmpty;
  if (!isCall && !isCallCancelled && !isChatMessage) return;
  try {
    await Firebase.initializeApp();
  } catch (_) {
    // Already initialized in this isolate — ignore.
  }
  if (isCall) {
    await ringFromPush(data);
  } else if (isCallCancelled) {
    await stopRingingFromPush(data);
  } else {
    await ackDeliveredInBackground(data);
  }
}

@lazySingleton
class PushNotificationService {
  final DioClient _dioClient;
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  StreamSubscription<String>? _tokenRefreshSub;
  StreamSubscription<RemoteMessage>? _foregroundSub;
  StreamSubscription<RemoteMessage>? _notificationTapSub;

  String? _lastToken;
  String? _localeOverride;

  /// The FCM token this device last registered with the server. Unlike
  /// `_lastToken` it is kept after [dispose], which deletes the token: the
  /// logout that runs after it still has to name this device to the server.
  String? get registeredDeviceToken => _registeredDeviceToken;
  String? _registeredDeviceToken;

  /// The same for the token that lets an iPhone ring while the app is closed.
  String? get registeredVoipToken => _registeredVoipToken;
  String? _registeredVoipToken;

  /// What the user can switch off one by one in the settings of Android. The
  /// server names one of these in each notification.
  @visibleForTesting
  static List<AndroidNotificationChannel> get androidChannels => [
    const AndroidNotificationChannel(
      'ciro_chat_messages',
      'Messages',
      description: 'New chat messages',
      importance: Importance.high,
    ),
    const AndroidNotificationChannel(
      'ciro_chat_reels',
      'Reels',
      description: 'Likes, comments, mentions and new followers',
      importance: Importance.defaultImportance,
    ),
    if (AppConstants.moneyFeatures) ...const [
      AndroidNotificationChannel(
        allowanceChannelId,
        'Allowance',
        description: 'Allowance payments, requests and purchases',
        importance: Importance.high,
      ),
      AndroidNotificationChannel(
        fuelChannelId,
        'Ciro Fuel',
        description: 'Payments and rejected fuelings for your cars',
        importance: Importance.high,
      ),
    ],
  ];

  static const String allowanceChannelId = 'allowance';
  static const String _allowancePayloadPrefix = 'allowance:';
  static const String fuelChannelId = 'fuel';
  static const String _fuelPayloadPrefix = 'fuel:';

  PushNotificationService(this._dioClient);

  static bool isAllowanceType(String? type) =>
      type != null && type.startsWith('allowance.');

  /// 027 Ciro Fuel pushes: `fuel.payment_completed`, `fuel.payment_failed`,
  /// `fuel.session_rejected` and the provisional request types.
  static bool isFuelType(String? type) =>
      type != null && type.startsWith('fuel.');

  /// Shows a local notification. A test replaces it, because the plugin needs
  /// a platform.
  @visibleForTesting
  Future<void> Function(
    int id,
    String? title,
    String? body,
    NotificationDetails details, {
    String? payload,
  })?
  showLocal;

  Future<void> _show(
    int id,
    String? title,
    String? body,
    NotificationDetails details, {
    String? payload,
  }) {
    final override = showLocal;
    if (override != null) {
      return override(id, title, body, details, payload: payload);
    }
    return _localNotifications.show(id, title, body, details, payload: payload);
  }

  /// Backend renders allowance pushes in this language (research R12).
  String get _currentLocale {
    final override = _localeOverride;
    if (override != null) return override;
    final context = globalNavigatorKey.currentContext;
    final code = context != null
        ? EasyLocalization.of(context)?.locale.languageCode
        : null;
    return code == 'ar' ? 'ar' : 'en';
  }

  /// Re-registers the device token with the new language so server-rendered
  /// allowance notifications follow the app language.
  Future<void> updateLocale(String languageCode) async {
    _localeOverride = languageCode == 'ar' ? 'ar' : 'en';
    final token = _lastToken;
    if (token != null) await _registerToken(token);
    final voipToken = _registeredVoipToken;
    if (token != null && voipToken != null) await _registerVoipToken(voipToken);
  }

  Future<void> init() async {
    await _initLocalNotifications();

    // Before the question about notifications: calls ring without them.
    VoipPush.onToken((token) => _registerVoipToken(token).ignore());
    _registerCurrentVoipToken().ignore();

    final messaging = FirebaseMessaging.instance;

    final settings = await messaging.requestPermission(
      alert: true,
      badge: true,
      sound: true,
    );
    if (settings.authorizationStatus == AuthorizationStatus.denied) return;

    _tokenRefreshSub = messaging.onTokenRefresh.listen(_registerToken);
    _foregroundSub = FirebaseMessaging.onMessage.listen(
      handleForegroundMessage,
    );
    _notificationTapSub = FirebaseMessaging.onMessageOpenedApp.listen(
      handleNotificationTap,
    );

    // FR-VoIP-12: wake the native call UI when a call push arrives while the app
    // is backgrounded or terminated (separate isolate, U1); also acks chat
    // messages as delivered there.
    FirebaseMessaging.onBackgroundMessage(firebaseBackgroundMessageHandler);

    // Last, and allowed to fail: without internet there is no token.
    await handleInitialNotification();
    await reregisterToken();
  }

  /// Registers this device's push tokens, also again after the server deleted
  /// them. Unlike [init] it adds no listeners.
  Future<void> reregisterToken() async {
    try {
      final token = await FirebaseMessaging.instance.getToken();
      if (token != null) await _registerToken(token);
    } catch (e) {
      debugPrint('[Push] Token re-registration failed: $e');
    }
    await _registerCurrentVoipToken();
  }

  Future<void> _registerCurrentVoipToken() async {
    final token = await VoipPush.token();
    if (token != null && token.isNotEmpty) await _registerVoipToken(token);
  }

  Future<void> dispose() async {
    await _tokenRefreshSub?.cancel();
    await _foregroundSub?.cancel();
    await _notificationTapSub?.cancel();
    _tokenRefreshSub = null;
    _foregroundSub = null;
    _notificationTapSub = null;
    _lastToken = null;
    VoipPush.onToken(null);

    // No `DELETE /auth/device-token` here: it removes the push tokens of all
    // the user's phones. Logout sends this phone's token in `/auth/logout`
    // (registeredDeviceToken), which removes only that one.

    try {
      await FirebaseMessaging.instance.deleteToken();
    } catch (e) {
      debugPrint('[Push] FCM token delete failed: $e');
    }

    await _localNotifications.cancelAll();
  }

  Future<void> _initLocalNotifications() async {
    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    const darwinSettings = DarwinInitializationSettings();
    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
    );
    await _localNotifications.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (details) {
        final payload = details.payload;
        if (payload == null || payload.isEmpty) return;
        if (payload.startsWith(_allowancePayloadPrefix)) {
          _navigateToAllowancePayload(payload).ignore();
        } else if (payload.startsWith(_fuelPayloadPrefix)) {
          _navigateToFuelPayload(payload);
        } else if (payload.startsWith('status:')) {
          navigateToStatusReaction(
            payload.substring('status:'.length),
          ).ignore();
        } else if (payload.startsWith('reel:') ||
            payload.startsWith('reelProfile:') ||
            payload.startsWith('reelOwnProfile:')) {
          navigateToReelsNotification(payload).ignore();
        } else {
          _navigateToRoom(payload).ignore();
        }
      },
    );

    if (Platform.isAndroid) {
      final android = _localNotifications
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      for (final channel in androidChannels) {
        await android?.createNotificationChannel(channel);
      }
    }
  }

  Future<void> _registerToken(String token) {
    _lastToken = token;
    _registeredDeviceToken = token;
    return _sendToken(token, Platform.isIOS ? 'apns' : 'fcm');
  }

  Future<void> _registerVoipToken(String token) {
    _registeredVoipToken = token;
    return _sendToken(token, 'apns-voip');
  }

  Future<void> _sendToken(String token, String platform) async {
    try {
      await _dioClient.dio.post(
        '/auth/device-token',
        data: {'token': token, 'platform': platform, 'locale': _currentLocale},
      );
      debugPrint('[Push] Token registered ($platform)');
    } on DioException catch (e) {
      debugPrint('[Push] Token registration failed: $e');
    }
  }

  void handleForegroundMessage(RemoteMessage message) {
    final type = message.data['type'] as String?;

    // 026 kids allowance: show the banner on its own channel/thread and
    // refresh the affected child (the socket event normally arrived already).
    if (isAllowanceType(type)) {
      final data = Map<String, dynamic>.from(message.data);
      getIt<AllowanceRealtimeSync>().handlePush(data).ignore();
      final notification = message.notification;
      if (notification == null) return;
      final childId = data['childId']?.toString() ?? '';
      _localNotifications.show(
        notification.hashCode,
        notification.title,
        notification.body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            allowanceChannelId,
            'Allowance',
            channelDescription: 'Allowance payments, requests and purchases',
            importance: Importance.high,
            priority: Priority.high,
            tag: 'allowance:$childId',
          ),
          iOS: DarwinNotificationDetails(
            threadIdentifier: 'allowance:$childId',
          ),
        ),
        payload: '$_allowancePayloadPrefix${jsonEncode(data)}',
      );
      return;
    }

    // 027 Ciro Fuel: show the banner and tell the live screens to refresh from
    // the server. The payload is only a pointer: nothing is cached from it.
    if (isFuelType(type)) {
      final data = Map<String, dynamic>.from(message.data);
      getIt<FuelEventBus>().notifyChanged();
      final notification = message.notification;
      if (notification == null) return;
      final carId = data['carId']?.toString() ?? '';
      _show(
        notification.hashCode,
        notification.title,
        notification.body,
        NotificationDetails(
          android: AndroidNotificationDetails(
            fuelChannelId,
            'Ciro Fuel',
            channelDescription: 'Payments and rejected fuelings for your cars',
            importance: Importance.high,
            priority: Priority.high,
            tag: 'fuel:$carId',
          ),
          iOS: DarwinNotificationDetails(threadIdentifier: 'fuel:$carId'),
        ),
        payload: '$_fuelPayloadPrefix${jsonEncode(data)}',
      ).ignore();
      return;
    }

    // 021-reels-video-feed (v2, FR-054): new follower / new like / mention.
    // v3 (FR-064): reelRejected — a moderation violation on the uploader's
    // own reel.
    if (type == 'newFollower' ||
        type == 'reelLike' ||
        type == 'reelMention' ||
        type == 'reelRejected') {
      final notification = message.notification;
      if (notification == null) return;
      _localNotifications.show(
        notification.hashCode,
        notification.title,
        notification.body,
        const NotificationDetails(
          android: AndroidNotificationDetails(
            'ciro_chat_reels',
            'Reels',
            channelDescription: 'Likes, follows, and mentions on Reels',
            importance: Importance.high,
            priority: Priority.high,
          ),
          iOS: DarwinNotificationDetails(threadIdentifier: 'reels'),
        ),
        payload: _reelsNotificationPayload(type!, message.data),
      );
      return;
    }

    // The socket normally says the same. The call shows once (FR-VoIP-01, E2).
    if (type == 'call') {
      getIt<CallCubit>().onCallPush(message.data);
      return;
    }
    if (type == 'callCancelled') {
      getIt<CallCubit>().onCallCancelledPush(message.data);
      return;
    }

    final notification = message.notification;
    if (notification == null) return;

    final roomId = message.data['roomId'] as String?;
    final statusId = message.data['statusId'] as String?;
    final payload = (type == 'statusReaction' && statusId != null)
        ? 'status:$statusId'
        : roomId;

    _localNotifications.show(
      notification.hashCode,
      notification.title,
      notification.body,
      NotificationDetails(
        android: AndroidNotificationDetails(
          'ciro_chat_messages',
          'Messages',
          channelDescription: 'New chat messages',
          importance: Importance.high,
          priority: Priority.high,
          groupKey: roomId,
          icon: '@mipmap/ic_launcher',
          color: const Color(0xFF4CAF50), // Green brand color
        ),
        iOS: const DarwinNotificationDetails(threadIdentifier: 'messages'),
      ),
      payload: payload,
    );
  }

  void handleNotificationTap(RemoteMessage message) {
    final type = message.data['type'] as String?;
    if (isAllowanceType(type)) {
      final data = Map<String, dynamic>.from(message.data);
      getIt<AllowanceRealtimeSync>().handlePush(data).ignore();
      navigateToAllowanceNotification(data).ignore();
      return;
    }
    if (isFuelType(type)) {
      getIt<FuelEventBus>().notifyChanged();
      navigateToFuelNotification(Map<String, dynamic>.from(message.data));
      return;
    }
    if (type == 'statusReaction') {
      final statusId = message.data['statusId'] as String?;
      if (statusId != null) navigateToStatusReaction(statusId).ignore();
      return;
    }
    if (type == 'newFollower' ||
        type == 'reelLike' ||
        type == 'reelMention' ||
        type == 'reelRejected') {
      navigateToReelsNotification(
        _reelsNotificationPayload(type!, message.data),
      ).ignore();
      return;
    }
    final roomId = message.data['roomId'] as String?;
    if (roomId != null) _navigateToRoom(roomId).ignore();
  }

  /// FR-054/FR-064: `reelLike`/`reelMention` → the reel; `newFollower` → the
  /// follower's profile; `reelRejected` → the current user's own profile
  /// (system-originated, no actorId — resolved at navigation time).
  /// Encoded as a payload string so the same routing logic serves both the
  /// FCM tap handler and the locally-shown banner tap (mirrors the existing
  /// `status:`-prefixed payload convention).
  String _reelsNotificationPayload(String type, Map<String, dynamic> data) {
    if (type == 'newFollower') {
      return 'reelProfile:${data['actorId']}';
    }
    if (type == 'reelRejected') {
      return 'reelOwnProfile:';
    }
    return 'reel:${data['reelId']}';
  }

  void _navigateToFuelPayload(String payload) {
    try {
      final decoded = jsonDecode(payload.substring(_fuelPayloadPrefix.length));
      if (decoded is! Map) return;
      navigateToFuelNotification(Map<String, dynamic>.from(decoded));
    } catch (e) {
      debugPrint('[Push] Bad fuel payload: $e');
    }
  }

  Future<void> _navigateToAllowancePayload(String payload) async {
    try {
      final decoded = jsonDecode(
        payload.substring(_allowancePayloadPrefix.length),
      );
      if (decoded is! Map) return;
      await navigateToAllowanceNotification(Map<String, dynamic>.from(decoded));
    } catch (e) {
      debugPrint('[Push] Bad allowance payload: $e');
    }
  }

  Future<void> _navigateToRoom(String roomId) async {
    final chatCubit = getIt<ChatCubit>();
    final room = await chatCubit.getRoomById(roomId);
    if (room != null) {
      appRouter.push(AppRouterName.chatRoom, extra: room);
    } else {
      appRouter.go(AppRouterName.home);
    }
  }
}
