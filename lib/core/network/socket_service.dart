import 'dart:async';

import 'package:ciro_chat_app/core/theme/app_constants.dart';
import 'package:socket_io_client/socket_io_client.dart' as IO;
import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';
import 'package:ciro_chat_app/core/di/injection.dart';
import 'package:ciro_chat_app/core/network/dio_client.dart'
    show globalOnUnauthorizedRedirect;
import 'package:ciro_chat_app/core/network/socket_events.dart';
import 'package:ciro_chat_app/core/network/socket_log.dart';
import 'package:ciro_chat_app/core/error/revocation_exception.dart';
import 'package:ciro_chat_app/core/services/token_refresh_service.dart';

@lazySingleton
class SocketService {
  IO.Socket? _socket;

  // Exposes declarative binding for WhatsApp-style Connecting... banner
  final ValueNotifier<bool> isConnectedNotifier = ValueNotifier(false);

  /// Synchronous connectivity check for guard clauses.
  bool get isConnected => _socket?.connected ?? false;

  /// True from [connect] until a deliberate [disconnect] (logout, app in the
  /// background). Automatic reconnects only run while this is true, so they
  /// never undo a deliberate disconnect.
  bool _wantConnected = false;

  /// Coalesces repeated `connect_error`s during auto-reconnect into one refresh.
  bool _authRefreshInFlight = false;

  // `io server disconnect` retries (the client does not retry that by itself).
  static const _serverDisconnectBackoff = [
    Duration(seconds: 1),
    Duration(seconds: 2),
    Duration(seconds: 5),
  ];

  /// A connection that lasted this long resets the retry count, so a server
  /// that accepts and then drops every connection can't cause endless retries.
  static const _stableConnection = Duration(seconds: 10);
  int _serverDisconnectRetries = 0;

  /// `connect_error` message when the server could not check the session
  /// (e.g. a database error). Retried with the backoff above, never a logout.
  static const _authCheckUnavailable = 'auth check unavailable';
  DateTime? _connectedAt;
  Timer? _serverDisconnectRetryTimer;

  /// Whether the app is on screen, as last reported by the lifecycle handler.
  /// Sent again on every connect, so a reconnect in the background still
  /// tells the server to push.
  bool _appForeground = true;

  // ── Chat callbacks ────────────────────────────────────────────────────────
  /// Multicast (018-snap-map-realtime): both ChatCubit (SQLite presence) and
  /// MapCubit (live marker status) must independently receive every
  /// `userStatus` event — a single-assignment callback would let one
  /// feature silently clobber the other's listener.
  final List<void Function(String userId, bool isOnline)> _userStatusListeners =
      [];

  void addUserStatusListener(
    void Function(String userId, bool isOnline) listener,
  ) {
    _userStatusListeners.add(listener);
  }

  void removeUserStatusListener(
    void Function(String userId, bool isOnline) listener,
  ) {
    _userStatusListeners.remove(listener);
  }

  // ── Kids allowance (026) — multicast, several Cubits listen at once ──────
  final List<void Function(Map<String, dynamic> data)>
  _allowanceUpdatedListeners = [];
  final List<void Function(Map<String, dynamic> data)>
  _allowanceRequestCreatedListeners = [];
  final List<void Function(Map<String, dynamic> data)>
  _allowanceRequestResolvedListeners = [];
  final List<void Function(Map<String, dynamic> data)>
  _familyLinkClaimedListeners = [];

  void addAllowanceUpdatedListener(
    void Function(Map<String, dynamic> data) listener,
  ) => _allowanceUpdatedListeners.add(listener);
  void removeAllowanceUpdatedListener(
    void Function(Map<String, dynamic> data) listener,
  ) => _allowanceUpdatedListeners.remove(listener);

  void addAllowanceRequestCreatedListener(
    void Function(Map<String, dynamic> data) listener,
  ) => _allowanceRequestCreatedListeners.add(listener);
  void removeAllowanceRequestCreatedListener(
    void Function(Map<String, dynamic> data) listener,
  ) => _allowanceRequestCreatedListeners.remove(listener);

  void addAllowanceRequestResolvedListener(
    void Function(Map<String, dynamic> data) listener,
  ) => _allowanceRequestResolvedListeners.add(listener);
  void removeAllowanceRequestResolvedListener(
    void Function(Map<String, dynamic> data) listener,
  ) => _allowanceRequestResolvedListeners.remove(listener);

  void addFamilyLinkClaimedListener(
    void Function(Map<String, dynamic> data) listener,
  ) => _familyLinkClaimedListeners.add(listener);
  void removeFamilyLinkClaimedListener(
    void Function(Map<String, dynamic> data) listener,
  ) => _familyLinkClaimedListeners.remove(listener);

  void _dispatch(
    List<void Function(Map<String, dynamic> data)> listeners,
    dynamic data,
  ) {
    if (data == null || data is! Map) return;
    final map = Map<String, dynamic>.from(data);
    for (final listener in List.of(listeners)) {
      listener(map);
    }
  }

  /// Fired when SERVER confirms it stored our message. pending → sent (1 grey tick)
  void Function(String clientMessageId, DateTime? createdAt)? onMessageSent;

  /// Fired when RECIPIENT device received our message. sent → delivered (2 grey ticks)
  void Function(List<String> clientMessageIds)? onMessageDelivered;

  /// Fired when RECIPIENT read our message. delivered → read (2 blue ticks)
  /// [readByCount] and [participantCount] are present for GROUP rooms only.
  void Function(
    List<String> clientMessageIds, {
    int? readByCount,
    int? participantCount,
  })?
  onMessageRead;

  /// Fired when WE receive a new message from another user.
  void Function(Map<String, dynamic> data)? onNewMessage;

  /// Fired after a successful socket reconnect — use to trigger REST status sync.
  /// Multicast (T007a): multiple features (ChatCubit, TranslationCubit) can
  /// each register their own listener without clobbering one another.
  final List<void Function()> _reconnectListeners = [];

  void addReconnectListener(void Function() listener) {
    _reconnectListeners.add(listener);
  }

  void removeReconnectListener(void Function() listener) {
    _reconnectListeners.remove(listener);
  }

  /// Fired when another user in the active room is typing.
  void Function(
    String roomId,
    String userId,
    String phoneNumber,
    bool isTyping,
  )?
  onUserTyping;

  // ── Call signaling callbacks (set by CallCubit) ───────────────────────────
  void Function(Map<String, dynamic> data)? onIncomingCall;

  /// The server finished setting up a new connection. A call that rings for
  /// this user was announced again ([onIncomingCall]) just before.
  void Function()? onReady;
  void Function(Map<String, dynamic> data)? onCallAccepted;
  void Function(Map<String, dynamic> data)? onCallRejected;
  // The server could not start our call: `{ reason: 'user_not_found' | ... }`.
  void Function(Map<String, dynamic> data)? onCallError;
  // Peer ended an established 1:1 call (backend `callEnded`). Without this the
  // other side stays stuck on the call screen after the peer hangs up.
  void Function(Map<String, dynamic> data)? onCallEnded;
  // 020-native-voip-callkit: incoming 1:1 call was answered/declined on another
  // device of the same user → suppress missed-call recording here (C2).
  void Function(Map<String, dynamic> data)? onCallHandledElsewhere;

  /// Fired when an admin updates the group name or avatar via PATCH /chat/group/:roomId.
  void Function(Map<String, dynamic> data)? onChatRoomUpdated;

  /// Fired when the current user is added to a brand-new chat room (e.g.
  /// someone else created a group and included them). Payload: `{ room: {...} }`.
  void Function(Map<String, dynamic> data)? onNewChatRoom;

  // ── Group call callbacks (set by CallCubit) ───────────────────────────────
  void Function(Map<String, dynamic> data)? onIncomingGroupCall;
  void Function(Map<String, dynamic> data)? onGroupCallParticipantJoined;
  void Function(Map<String, dynamic> data)? onGroupCallParticipantLeft;
  void Function(Map<String, dynamic> data)? onGroupCallRecordingStateChanged;
  // FR-038: active-call state for Join Call pill (also replayed on reconnect)
  void Function(Map<String, dynamic> data)? onGroupCallActive;
  void Function(Map<String, dynamic> data)? onGroupCallEnded;

  // ── Screen share callbacks (set by CallCubit) ────────────────────────────
  void Function(
    String chatRoomId,
    String userId,
    String userName,
    bool isSharing,
    bool withAudio,
  )?
  onScreenShareStateChanged;
  void Function(String chatRoomId)? onScreenShareAccepted;
  void Function(
    String chatRoomId,
    String activeSharerUserId,
    String activeSharerName,
    String reason,
  )?
  onScreenShareRejected;

  // ── Status updates callbacks ──────────────────────────────────────────────
  void Function(Map<String, dynamic> data)? onStatusReceived;

  /// Fired when SERVER confirms it stored our uploaded status. pending → synced
  void Function(Map<String, dynamic> data)? onStatusUploaded;

  /// Fired when someone views one of OUR statuses.
  void Function(Map<String, dynamic> data)? onStatusViewerAdded;

  /// Fired when someone reacts to one of OUR statuses.
  void Function(Map<String, dynamic> data)? onStatusReacted;

  /// FR-022: Fired when someone deletes a message for everyone.
  void Function(String clientMessageId)? onMessageDeleted;

  /// The server refused a message for good; see [SocketEvents.messageFailed].
  void Function(String clientMessageId)? onMessageFailed;

  /// FR-022: the server refused our "delete for everyone" (e.g. past the
  /// delete window). Sent to the sender only.
  void Function(String clientMessageId, String reason)? onMessageDeleteFailed;

  // ── Map callbacks (set by MapCubit, 018-snap-map-realtime) ───────────────
  /// Batched live location updates for authorized contacts (FR-006a). Each
  /// item in the list is a raw map; the datasource parses into
  /// `LocationUpdateModel`.
  void Function(List<Map<String, dynamic>> updates)? onLocationUpdate;

  /// Fired when an authorized contact enables Ghost Mode (or otherwise stops
  /// sharing) — the marker for `userId` must be removed.
  void Function(String userId)? onLocationHidden;

  /// 018-snap-map-realtime: a new "Show on Map" status was just posted —
  /// Explore-tab viewers should see the pin live, not only after their next
  /// REST refresh. Raw map matches the `/map/visible`-style shape so it can
  /// be parsed by the same `MapUserModel.fromJson`.
  void Function(Map<String, dynamic> json)? onExploreStatusAdded;

  /// Every `voiceTranslate:*` event the server sends, by event name.
  void Function(String event, Map<String, dynamic> data)? onVoiceTranslate;

  /// The calls in which somebody has this user's voice translated now
  /// (`translation:translatedRooms`). The server sends all of them on every
  /// change and on every connection. Kept here because the event can come
  /// before the call screen is open.
  final ValueNotifier<Set<String>> translatedRooms = ValueNotifier(const {});

  // ── Translation callbacks (set by TranslationCubit) ───────────────────────
  /// `translation:subscribed` — `pending -> active`.
  void Function(Map<String, dynamic> data)? onTranslationSubscribed;

  /// `translation:unsubscribed` — confirms `-> off` (informational only).
  void Function(String speakerId)? onTranslationUnsubscribed;

  /// `translation:denied` — `pending -> denied`.
  void Function(String speakerId, String reason)? onTranslationDenied;

  /// `translation_unavailable` — `active -> unavailable`.
  void Function(String speakerId, String reason, bool transient)?
  onTranslationUnavailable;

  /// `credits_low` — sent once per translation, shortly before it stops.
  void Function(String speakerId, int remainingSeconds)? onCreditsLow;

  /// `credits_exhausted` — the server stopped translating this speaker.
  void Function(String speakerId)? onCreditsExhausted;

  /// Connects to the NestJS WebSocket Gateway.
  /// ONLY call this after the backend has definitively verified the token
  /// (i.e., inside AuthCubit after checkAuthStatus() or verifyOtp() succeeds).
  /// This method is a pure primitive — it trusts its caller completely.
  void connect(String token) {
    if (token.isEmpty) {
      debugPrint('[SocketService] connect() called with empty token — ignored');
      return;
    }
    // The start of the app and a call push can both ask for the connection.
    // A second one would cut off a call that the first one just answered.
    if (token == _token && _socket != null && (isConnected || _justOpened)) {
      return;
    }
    _serverDisconnectRetries = 0;
    _open(token);
  }

  String? _token;
  DateTime? _openedAt;
  bool get _justOpened {
    final openedAt = _openedAt;
    return openedAt != null &&
        DateTime.now().difference(openedAt) < const Duration(seconds: 5);
  }

  /// Connects with the stored session: a call push can wake the app while the
  /// socket is closed. [renew] replaces a socket that looks open but may be
  /// dead, because the phone slept. False when nobody is logged in.
  Future<bool> connectWithSession({bool renew = false}) async {
    if (isConnected && !renew) return true;
    try {
      final token = await getIt<TokenRefreshService>().getValidAccessToken();
      if (token == null || token.isEmpty) return false;
      if (renew) _teardown();
      connect(token);
      return true;
    } on RevocationException catch (revoked) {
      debugPrint('[SocketService] Session revoked: $revoked');
      globalOnUnauthorizedRedirect?.call();
      return false;
    } catch (e) {
      // The session may be fine: the caller waits for the connection anyway.
      debugPrint('[SocketService] Connecting failed: $e');
      return true;
    }
  }

  /// Reconnects with [token] when the socket should be up but is not (not
  /// after a deliberate [disconnect]). Returns whether it reconnected.
  bool reconnectIfDropped(String token) {
    if (token.isEmpty || !_wantConnected || isConnected) return false;
    connect(token);
    return true;
  }

  /// Tells the server whether the app is on screen. The socket stays up for a
  /// while in the background, and without this the server sends no push for
  /// messages that arrive then.
  void setAppForeground(bool foreground) {
    if (_appForeground == foreground) return;
    _appForeground = foreground;
    _emitAppState();
  }

  void _emitAppState() {
    if (!isConnected) return;
    _socket?.emit(SocketEvents.appState, {
      'state': _appForeground ? 'foreground' : 'background',
    });
  }

  void _logEvent(String event, Object? data) =>
      debugPrint(describeSocketEvent(event, data));

  void _open(String token) {
    // Tear down any previous socket cleanly before creating a new one.
    // This prevents duplicate listeners if connect() is called more than once
    // (e.g., during mid-session token refresh via DioClient).
    _teardown();
    _wantConnected = true;
    _connectedAt = null;
    _token = token;
    _openedAt = DateTime.now();

    final socket = IO.io(
      AppConstants.apiBaseUrl,
      IO.OptionBuilder()
          .setTransports(['websocket'])
          .disableAutoConnect()
          .setAuth({'token': token})
          .build(),
    );
    _socket = socket;

    _socket?.connect();

    _socket?.onConnect((_) {
      debugPrint('[SocketService] Connected');
      _connectedAt = DateTime.now();
      isConnectedNotifier.value = true;
      _emitAppState();
      // Notify listeners so they can trigger REST status sync / re-subscribe
      // flows for missed events. Copy the list — a listener may
      // add/remove itself during iteration.
      for (final listener in List<void Function()>.from(_reconnectListeners)) {
        listener();
      }
    });

    _socket?.onConnectError((err) async {
      debugPrint('Socket Connect Error: $err');
      isConnectedNotifier.value = false;

      final errorStr = err.toString().toLowerCase();
      if (errorStr.contains('jwt expired') ||
          errorStr.contains('unauthorized') ||
          errorStr.contains('401')) {
        await _handleTokenRefresh();
      } else if (errorStr.contains(_authCheckUnavailable)) {
        // The server could not check the session; the token may be fine.
        // The client does not retry a handshake the server refused.
        _scheduleServerDisconnectRetry(socket);
      }
    });

    _socket?.onDisconnect((reason) async {
      debugPrint('Socket Disconnected: $reason');
      isConnectedNotifier.value = false;

      final reasonStr = reason.toString().toLowerCase();
      if (reasonStr.contains('jwt expired') ||
          reasonStr.contains('unauthorized') ||
          reasonStr.contains('401')) {
        await _handleTokenRefresh();
      } else if (reasonStr.contains('io server disconnect')) {
        // The server closed the socket, so the client won't retry by itself.
        // `io client disconnect` is our own disconnect and stays closed.
        _scheduleServerDisconnectRetry(socket);
      }
    });

    // The server revoked this session (logout on this or another device,
    // session replaced). Stop all reconnects before logging out, so nothing
    // retries with the dead tokens.
    _socket?.on(SocketEvents.sessionRevoked, (data) {
      _logEvent('sessionRevoked', data);
      _wantConnected = false;
      _serverDisconnectRetryTimer?.cancel();
      _serverDisconnectRetryTimer = null;
      globalOnUnauthorizedRedirect?.call(
        reason: data is Map ? data['reason']?.toString() : null,
      );
    });

    // ── Chat events ───────────────────────────────────────────────────────
    // NOTE: socket.io-client (Dart) delivers event payloads as Map<dynamic,dynamic>,
    // NOT Map<String,dynamic>. Never use `data as Map<String,dynamic>` or
    // `data is Map<String,dynamic>` — both fail silently at runtime.
    // Always guard with `data is! Map`, then use Map<String,dynamic>.from(data as Map).

    // SERVER confirmed storage: pending → sent (1 grey tick)
    _socket?.on('messageSent', (data) {
      if (data == null || data is! Map) return;
      final map = Map<String, dynamic>.from(data);
      final id = map['clientMessageId']?.toString();
      final createdAtStr = map['createdAt']?.toString();
      final createdAt = createdAtStr != null
          ? DateTime.tryParse(createdAtStr)
          : null;
      if (id != null && id.isNotEmpty) onMessageSent?.call(id, createdAt);
    });

    // RECIPIENT device acknowledged receipt: sent → delivered (2 grey ticks)
    _socket?.on('messageDelivered', (data) {
      _logEvent('messageDelivered', data);
      if (data == null || data is! Map) return;
      final map = Map<String, dynamic>.from(data);
      final ids = map['clientMessageIds'] as List<dynamic>?;
      if (ids != null)
        onMessageDelivered?.call(ids.map((e) => e.toString()).toList());
    });

    // RECIPIENT read the message: delivered → read (2 blue ticks)
    _socket?.on('messageRead', (data) {
      _logEvent('messageRead', data);
      if (data == null || data is! Map) return;
      final map = Map<String, dynamic>.from(data);
      final ids = map['clientMessageIds'] as List<dynamic>?;
      if (ids != null) {
        final readByCount = map['readByCount'] as int?;
        final participantCount = map['participantCount'] as int?;
        onMessageRead?.call(
          ids.map((e) => e.toString()).toList(),
          readByCount: readByCount,
          participantCount: participantCount,
        );
      }
    });

    // Inbound message from another user.
    _socket?.on('receiveMessage', (data) {
      if (data == null || data is! Map) return;
      onNewMessage?.call(Map<String, dynamic>.from(data));
    });
    // Legacy name — keep both until backend is fully migrated.
    _socket?.on('newMessage', (data) {
      if (data == null || data is! Map) return;
      onNewMessage?.call(Map<String, dynamic>.from(data));
    });

    // Inbound typing indicator
    _socket?.on('userTyping', (data) {
      if (data == null || data is! Map) return;
      final roomId = data['chatRoomId']?.toString() ?? '';
      final userId = data['userId']?.toString() ?? '';
      final phoneNumber = data['phoneNumber']?.toString() ?? '';
      final isTyping = data['isTyping'] == true;
      onUserTyping?.call(roomId, userId, phoneNumber, isTyping);
    });

    // ── Call signaling events ─────────────────────────────────────────────
    _socket?.on('connected', (_) => onReady?.call());

    _socket?.on('incomingCall', (data) {
      _logEvent('incomingCall', data);
      if (data == null || data is! Map) return;
      onIncomingCall?.call(Map<String, dynamic>.from(data));
    });

    _socket?.on('callAccepted', (data) {
      _logEvent('callAccepted', data);
      if (data == null || data is! Map) return;
      onCallAccepted?.call(Map<String, dynamic>.from(data));
    });

    _socket?.on('callRejected', (data) {
      _logEvent('callRejected', data);
      if (data == null || data is! Map) return;
      onCallRejected?.call(Map<String, dynamic>.from(data));
    });

    _socket?.on('callError', (data) {
      _logEvent('callError', data);
      onCallError?.call(
        data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{},
      );
    });

    _socket?.on('callEnded', (data) {
      _logEvent('callEnded', data);
      onCallEnded?.call(
        data is Map ? Map<String, dynamic>.from(data) : <String, dynamic>{},
      );
    });

    _socket?.on('callHandledElsewhere', (data) {
      _logEvent('callHandledElsewhere', data);
      if (data == null || data is! Map) return;
      onCallHandledElsewhere?.call(Map<String, dynamic>.from(data));
    });

    _socket?.on('userStatus', (data) {
      if (data == null || data is! Map) return;
      final userId = data['userId']?.toString() ?? '';
      final isOnline = data['isOnline'] == true;
      if (userId.isEmpty) return;
      for (final listener in List<void Function(String, bool)>.from(
        _userStatusListeners,
      )) {
        listener(userId, isOnline);
      }
    });

    // ── Status events ─────────────────────────────────────────────────────
    _socket?.on('statusReceived', (data) {
      _logEvent('statusReceived', data);
      if (data == null || data is! Map) return;
      onStatusReceived?.call(Map<String, dynamic>.from(data));
    });

    // SERVER confirmed status storage: pending → synced (mirrors messageSent ACK)
    _socket?.on('statusUploaded', (data) {
      _logEvent('statusUploaded', data);
      if (data == null || data is! Map) return;
      onStatusUploaded?.call(Map<String, dynamic>.from(data));
    });

    // Someone viewed one of our statuses
    _socket?.on('statusViewerAdded', (data) {
      _logEvent('statusViewerAdded', data);
      if (data == null || data is! Map) return;
      onStatusViewerAdded?.call(Map<String, dynamic>.from(data));
    });

    // Someone reacted to one of our statuses
    _socket?.on('statusReacted', (data) {
      _logEvent('statusReacted', data);
      if (data == null || data is! Map) return;
      onStatusReacted?.call(Map<String, dynamic>.from(data));
    });

    // ── FR-022: Message deletion ──────────────────────────────────────────
    _socket?.on('messageDeleted', (data) {
      _logEvent('messageDeleted', data);
      if (data == null || data is! Map) return;
      final clientMsgId = data['clientMessageId']?.toString() ?? '';
      if (clientMsgId.isNotEmpty) onMessageDeleted?.call(clientMsgId);
    });

    _socket?.on(SocketEvents.messageFailed, (data) {
      _logEvent('messageFailed', data);
      if (data is! Map) return;
      final clientMsgId = data['clientMessageId']?.toString() ?? '';
      if (clientMsgId.isNotEmpty) onMessageFailed?.call(clientMsgId);
    });

    _socket?.on(SocketEvents.messageDeleteFailed, (data) {
      _logEvent('messageDeleteFailed', data);
      if (data == null || data is! Map) return;
      final map = Map<String, dynamic>.from(data);
      final clientMsgId = map['clientMessageId']?.toString() ?? '';
      final reason = map['reason']?.toString() ?? '';
      if (clientMsgId.isNotEmpty) {
        onMessageDeleteFailed?.call(clientMsgId, reason);
      }
    });

    // ── 018-snap-map-realtime: batched live location + visibility events ───
    _socket?.on('locationUpdate', (data) {
      if (data == null || data is! Map) return;
      final map = Map<String, dynamic>.from(data);
      final raw = map['updates'];
      if (raw is! List) return;
      final updates = raw
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
      if (updates.isNotEmpty) onLocationUpdate?.call(updates);
    });

    _socket?.on('locationHidden', (data) {
      if (data == null || data is! Map) return;
      final map = Map<String, dynamic>.from(data);
      final userId = map['userId']?.toString() ?? '';
      if (userId.isNotEmpty) onLocationHidden?.call(userId);
    });

    _socket?.on('exploreStatusAdded', (data) {
      if (data == null || data is! Map) return;
      onExploreStatusAdded?.call(Map<String, dynamic>.from(data));
    });

    // ── Group call signaling events ───────────────────────────────────────
    _socket?.on('incomingGroupCall', (data) {
      _logEvent('incomingGroupCall', data);
      if (data == null || data is! Map) return;
      final map = Map<String, dynamic>.from(data);
      onIncomingGroupCall?.call(map);
    });

    _socket?.on('groupCallParticipantJoined', (data) {
      _logEvent('groupCallParticipantJoined', data);
      if (data == null || data is! Map) return;
      final map = Map<String, dynamic>.from(data);
      onGroupCallParticipantJoined?.call(map);
    });

    _socket?.on('groupCallParticipantLeft', (data) {
      _logEvent('groupCallParticipantLeft', data);
      if (data == null || data is! Map) return;
      final map = Map<String, dynamic>.from(data);
      onGroupCallParticipantLeft?.call(map);
    });

    _socket?.on('groupCallRecordingStateChanged', (data) {
      _logEvent('groupCallRecordingStateChanged', data);
      if (data == null || data is! Map) return;
      final map = Map<String, dynamic>.from(data);
      onGroupCallRecordingStateChanged?.call(map);
    });

    // FR-038: broadcast on call start + replayed on socket reconnect
    _socket?.on('groupCallActive', (data) {
      _logEvent('groupCallActive', data);
      if (data == null || data is! Map) return;
      onGroupCallActive?.call(Map<String, dynamic>.from(data));
    });

    // FR-038: broadcast when last participant leaves
    _socket?.on('groupCallEnded', (data) {
      _logEvent('groupCallEnded', data);
      if (data == null || data is! Map) return;
      onGroupCallEnded?.call(Map<String, dynamic>.from(data));
    });

    // ── Group/room metadata updates ───────────────────────────────────────────
    _socket?.on('chatRoomUpdated', (data) {
      _logEvent('chatRoomUpdated', data);
      if (data == null || data is! Map) return;
      onChatRoomUpdated?.call(Map<String, dynamic>.from(data));
    });

    _socket?.on('newChatRoom', (data) {
      _logEvent('newChatRoom', data);
      if (data == null || data is! Map) return;
      onNewChatRoom?.call(Map<String, dynamic>.from(data));
    });

    // ── Screen share events (T007) ────────────────────────────────────────
    _socket?.on('screenShareStateChanged', (data) {
      _logEvent('screenShareStateChanged', data);
      if (data == null || data is! Map) return;
      final map = Map<String, dynamic>.from(data);
      final chatRoomId = map['chatRoomId']?.toString() ?? '';
      final userId = map['userId']?.toString() ?? '';
      final userName = map['userName']?.toString() ?? '';
      final isSharing = map['isSharing'] == true;
      final withAudio = map['withAudio'] == true;
      if (chatRoomId.isEmpty || userId.isEmpty) return;
      onScreenShareStateChanged?.call(
        chatRoomId,
        userId,
        userName,
        isSharing,
        withAudio,
      );
    });

    _socket?.on('screenShareAccepted', (data) {
      _logEvent('screenShareAccepted', data);
      if (data == null || data is! Map) return;
      final map = Map<String, dynamic>.from(data);
      final chatRoomId = map['chatRoomId']?.toString() ?? '';
      if (chatRoomId.isEmpty) return;
      onScreenShareAccepted?.call(chatRoomId);
    });

    _socket?.on('screenShareRejected', (data) {
      _logEvent('screenShareRejected', data);
      if (data == null || data is! Map) return;
      final map = Map<String, dynamic>.from(data);
      final chatRoomId = map['chatRoomId']?.toString() ?? '';
      final activeSharerUserId = map['activeSharerUserId']?.toString() ?? '';
      final activeSharerName = map['activeSharerName']?.toString() ?? '';
      final reason = map['reason']?.toString() ?? '';
      if (chatRoomId.isEmpty) return;
      onScreenShareRejected?.call(
        chatRoomId,
        activeSharerUserId,
        activeSharerName,
        reason,
      );
    });

    // ── Kids allowance events (026, contracts/socket-events.md) ───────────
    _socket?.on(
      SocketEvents.allowanceUpdated,
      (data) => _dispatch(_allowanceUpdatedListeners, data),
    );
    _socket?.on(
      SocketEvents.allowanceRequestCreated,
      (data) => _dispatch(_allowanceRequestCreatedListeners, data),
    );
    _socket?.on(
      SocketEvents.allowanceRequestResolved,
      (data) => _dispatch(_allowanceRequestResolvedListeners, data),
    );
    _socket?.on(
      SocketEvents.familyLinkClaimed,
      (data) => _dispatch(_familyLinkClaimedListeners, data),
    );

    // ── Talk and translate events ─────────────────────────────────────────
    for (final event in const [
      SocketEvents.voiceTranslateReady,
      SocketEvents.voiceTranslateText,
      SocketEvents.voiceTranslateAudio,
      SocketEvents.voiceTranslateDone,
      SocketEvents.voiceTranslateError,
    ]) {
      _socket?.on(event, (data) {
        if (data is! Map) return;
        onVoiceTranslate?.call(event, Map<String, dynamic>.from(data));
      });
    }

    // ── Translation events ────────────────────────────────────────────────
    _socket?.on(SocketEvents.translationSubscribed, (data) {
      _logEvent('translation:subscribed', data);
      if (data == null || data is! Map) return;
      final map = Map<String, dynamic>.from(data);
      if ('${map['speakerId'] ?? ''}'.isEmpty) return;
      onTranslationSubscribed?.call(map);
    });

    _socket?.on(SocketEvents.translationUnsubscribed, (data) {
      _logEvent('translation:unsubscribed', data);
      if (data == null || data is! Map) return;
      final map = Map<String, dynamic>.from(data);
      final speakerId = map['speakerId']?.toString() ?? '';
      if (speakerId.isEmpty) return;
      onTranslationUnsubscribed?.call(speakerId);
    });

    _socket?.on(SocketEvents.translationDenied, (data) {
      _logEvent('translation:denied', data);
      if (data == null || data is! Map) return;
      final map = Map<String, dynamic>.from(data);
      final speakerId = map['speakerId']?.toString() ?? '';
      final reason = map['reason']?.toString() ?? '';
      if (speakerId.isEmpty) return;
      onTranslationDenied?.call(speakerId, reason);
    });

    _socket?.on(SocketEvents.translationUnavailable, (data) {
      _logEvent('translation_unavailable', data);
      if (data == null || data is! Map) return;
      final map = Map<String, dynamic>.from(data);
      final speakerId = map['speakerId']?.toString() ?? '';
      final reason = map['reason']?.toString() ?? '';
      final transient = map['transient'] == true;
      if (speakerId.isEmpty) return;
      onTranslationUnavailable?.call(speakerId, reason, transient);
    });

    _socket?.on(SocketEvents.translatedRooms, (data) {
      _logEvent('translation:translatedRooms', data);
      final roomIds = data is Map ? data['roomIds'] : null;
      if (roomIds is! List) return;
      translatedRooms.value = {for (final id in roomIds) '$id'};
    });

    _socket?.on(SocketEvents.creditsLow, (data) {
      _logEvent('credits_low', data);
      if (data is! Map) return;
      final speakerId = data['speakerId']?.toString() ?? '';
      final remaining = data['remainingSeconds'];
      if (speakerId.isEmpty || remaining is! num) return;
      onCreditsLow?.call(speakerId, remaining.toInt());
    });

    _socket?.on(SocketEvents.creditsExhausted, (data) {
      _logEvent('credits_exhausted', data);
      if (data is! Map) return;
      final speakerId = data['speakerId']?.toString() ?? '';
      if (speakerId.isEmpty) return;
      onCreditsExhausted?.call(speakerId);
    });
  }

  // ── Chat emitters ─────────────────────────────────────────────────────────

  /// Joins a chat room's socket channel. Call this immediately after a JIT
  /// room is created so the backend starts routing messages to this client.
  void joinRoom(String roomId) {
    _socket?.emit('joinRoom', {'roomId': roomId});
    debugPrint('[SocketService] Joined room: $roomId');
  }

  /// Emits a typing indicator event for the specified room.
  void emitTyping(String roomId, bool isTyping) {
    if (roomId.isNotEmpty && (_socket?.connected ?? false)) {
      _socket?.emit('typing', {'roomId': roomId, 'isTyping': isTyping});
    }
  }

  void sendMessage({
    required String roomId,
    required String messageId,
    required String text,
    required String type,
    String? fileUrl,
    Map<String, dynamic>? metadata,
  }) {
    if (_socket != null && _socket!.connected) {
      final payload = <String, dynamic>{
        'chatRoomId': roomId,
        'clientMessageId': messageId,
        'content': text,
        'type': type,
      };
      if (fileUrl != null && fileUrl.isNotEmpty) payload['fileUrl'] = fileUrl;
      if (metadata != null && metadata.isNotEmpty) {
        payload['metadata'] = metadata;
      }

      _socket!.emit('sendMessage', payload);
    } else {
      debugPrint('Socket offline: Cannot send message instantly');
    }
  }

  /// Emits `markDelivered` so the SENDER's UI promotes to 2 grey ticks.
  /// Call this immediately when WE receive a message (recipient side).
  void markDelivered({
    required String roomId,
    required List<String> messageIds,
  }) {
    _socket?.emit('markDelivered', {
      'chatRoomId': roomId,
      'clientMessageIds': messageIds,
    });
  }

  /// Emits `markRead` so the SENDER's UI promotes to 2 blue ticks.
  /// Only call this when the user is ACTIVELY viewing the room.
  void markRead({required String roomId, required List<String> messageIds}) {
    _socket?.emit('markRead', {
      'chatRoomId': roomId,
      'clientMessageIds': messageIds,
    });
  }

  // ── Call signaling emitters ───────────────────────────────────────────────

  /// Step 1 — Caller initiates call
  void requestCall({required String targetUserId, bool isVideo = true}) {
    debugPrint('[CALL] requestCall');
    _socket?.emit('requestCall', {
      'targetUserId': targetUserId,
      'isVideo': isVideo,
    });
  }

  /// Step 2a — Receiver accepts
  void acceptCall({required String callerId}) {
    _socket?.emit('acceptCall', {'callerId': callerId});
  }

  /// Step 2b — Receiver declines
  void rejectCall({required String callerId}) {
    _socket?.emit('rejectCall', {'callerId': callerId});
  }

  /// Either side ends the active call
  void endCall() {
    _socket?.emit('endCall', {});
  }

  // ── Group call emitters ───────────────────────────────────────────────────

  /// Caller initiates a group call — backend fans out `incomingGroupCall` to room members.
  void requestGroupCall({required String chatRoomId, required bool isVideo}) {
    _socket?.emit('requestGroupCall', {
      'chatRoomId': chatRoomId,
      'isVideo': isVideo,
    });
  }

  /// Invited member accepts the group call — backend issues a LiveKit token.
  void acceptGroupCall({required String chatRoomId}) {
    _socket?.emit('acceptGroupCall', {'chatRoomId': chatRoomId});
  }

  /// Member declines the invitation — no broadcast to others.
  void declineGroupCall({required String chatRoomId}) {
    _socket?.emit('declineGroupCall', {'chatRoomId': chatRoomId});
  }

  /// Participant leaves an active group call.
  void leaveGroupCall({required String chatRoomId}) {
    _socket?.emit('leaveGroupCall', {'chatRoomId': chatRoomId});
  }

  /// Notifies all participants that this client started or stopped local recording.
  /// [hasVideo] indicates whether this is a video recording (MP4) or audio only (M4A).
  void emitGroupCallRecordingStateChanged({
    required String chatRoomId,
    required bool isRecording,
    bool hasVideo = false,
  }) {
    _socket?.emit('groupCallRecordingStateChanged', {
      'chatRoomId': chatRoomId,
      'isRecording': isRecording,
      'hasVideo': hasVideo,
    });
  }

  // ── Screen share emitters (T008) ────────────────────────────────────────

  void emitScreenShareStateChanged({
    required String chatRoomId,
    required String userId,
    required String userName,
    required bool isSharing,
    required bool withAudio,
  }) {
    _socket?.emit('screenShareStateChanged', {
      'chatRoomId': chatRoomId,
      'userId': userId,
      'userName': userName,
      'isSharing': isSharing,
      'withAudio': withAudio,
    });
  }

  /// Sends a `voiceTranslate:*` event. Nothing is sent while disconnected: the
  /// client would keep it and send old speech after it reconnects.
  void emitVoiceTranslate(String event, Map<String, dynamic> payload) {
    if (!isConnected) return;
    _socket?.emit(event, payload);
  }

  // ── Translation emitters ──────────────────────────────────────────────────

  /// FR-001: enable live translation of [speakerId] into [targetLanguage].
  void emitTranslationSubscribe({
    required String roomId,
    required String speakerId,
    required String targetLanguage,
    required String mode,
  }) {
    _socket?.emit(SocketEvents.translationSubscribe, {
      'roomId': roomId,
      'speakerId': speakerId,
      'targetLanguage': targetLanguage,
      'mode': mode,
    });
  }

  /// FR-002/FR-013: stop translating [speakerId] for this listener.
  void emitTranslationUnsubscribe({
    required String roomId,
    required String speakerId,
  }) {
    _socket?.emit(SocketEvents.translationUnsubscribe, {
      'roomId': roomId,
      'speakerId': speakerId,
    });
  }

  /// US3: switch [speakerId]'s target language mid-call.
  void emitTranslationChangeLanguage({
    required String roomId,
    required String speakerId,
    required String targetLanguage,
    required String mode,
  }) {
    _socket?.emit(SocketEvents.translationChangeLanguage, {
      'roomId': roomId,
      'speakerId': speakerId,
      'targetLanguage': targetLanguage,
      'mode': mode,
    });
  }

  // ── Status emitters ─────────────────────────────────────────────────────
  void uploadStatus(Map<String, dynamic> statusPayload) {
    _socket?.emit('uploadStatus', statusPayload);
  }

  void notifyStatusViewed(String statusId) {
    _socket?.emit('statusViewed', {'statusId': statusId});
  }

  // ── FR-022: Message Deletion ─────────────────────────────────────────────
  /// [chatRoomId] tells the server which room to broadcast `messageDeleted`
  /// to; without it the other side never hears about the delete.
  void deleteMessageForEveryone(String clientMessageId, String chatRoomId) {
    _socket?.emit(SocketEvents.deleteForEveryone, {
      'clientMessageId': clientMessageId,
      if (chatRoomId.isNotEmpty) 'chatRoomId': chatRoomId,
    });
  }

  /// Throttled live-location broadcast (FR-006, R4). The server persists
  /// immediately and fans this out in ~5s server-side batches (FR-006a).
  void shareLocation({required double longitude, required double latitude}) {
    _socket?.emit('shareLocation', {
      'longitude': longitude,
      'latitude': latitude,
    });
  }

  /// The explicit "Stop Sharing" action — tells the server to drop this user
  /// from Following-tab queries and immediately notify already-open viewers
  /// (via `locationHidden`) instead of leaving a stale marker on their map.
  void stopSharingLocation() {
    _socket?.emit('stopSharingLocation', {});
  }

  void disconnect() {
    _wantConnected = false;
    _teardown();
    translatedRooms.value = const {};
  }

  void _teardown() {
    _serverDisconnectRetryTimer?.cancel();
    _serverDisconnectRetryTimer = null;
    _socket?.disconnect();
    _socket?.dispose();
    _socket = null;
  }

  void _scheduleServerDisconnectRetry(IO.Socket socket) {
    if (!_wantConnected || !identical(_socket, socket)) return;
    final connectedAt = _connectedAt;
    if (connectedAt != null &&
        DateTime.now().difference(connectedAt) >= _stableConnection) {
      _serverDisconnectRetries = 0;
    }
    if (_serverDisconnectRetries >= _serverDisconnectBackoff.length) {
      debugPrint(
        '[SocketService] Server closed the socket again; giving up after '
        '${_serverDisconnectBackoff.length} retries',
      );
      return;
    }
    final delay = _serverDisconnectBackoff[_serverDisconnectRetries++];
    debugPrint(
      '[SocketService] Server closed the socket; reconnecting in ${delay.inSeconds}s',
    );
    _serverDisconnectRetryTimer?.cancel();
    _serverDisconnectRetryTimer = Timer(delay, () async {
      if (!_wantConnected || !identical(_socket, socket)) return;
      try {
        final token = await getIt<TokenRefreshService>().getValidAccessToken();
        if (token == null || !_wantConnected || !identical(_socket, socket)) {
          return;
        }
        _open(token);
      } on RevocationException catch (revoked) {
        debugPrint('[SocketService] Session revoked: $revoked');
        globalOnUnauthorizedRedirect?.call();
      } catch (e) {
        debugPrint('[SocketService] Reconnect after server close failed: $e');
      }
    });
  }

  Future<void> _handleTokenRefresh() async {
    if (_authRefreshInFlight) return;
    _authRefreshInFlight = true;
    debugPrint(
      '[SocketService] Token expired. Pausing reconnection and triggering refresh...',
    );
    final socket = _socket;
    socket?.disconnect();

    try {
      final newAccess = await getIt<TokenRefreshService>().refreshTokens();

      if (!_wantConnected) {
        debugPrint(
          '[SocketService] Refresh successful, but the socket was closed on purpose meanwhile',
        );
        return;
      }
      debugPrint(
        '[SocketService] Refresh successful. Resuming socket connection...',
      );
      final current = _socket;
      if (current == null) {
        connect(newAccess);
      } else if (identical(current, socket)) {
        current.auth = {'token': newAccess};
        current.connect();
      }
      // Otherwise a newer socket replaced this one, with its own token.
    } on RevocationException catch (revoked) {
      debugPrint('[SocketService] Session revoked: $revoked');
      // Full V-A teardown runs inside globalOnUnauthorizedRedirect.
      globalOnUnauthorizedRedirect?.call();
    } catch (e) {
      // Non-terminal failure: leave the socket disconnected; the next
      // reconnect attempt (or a fresh HTTP request triggering DioClient's
      // refresh path) will retry. Do NOT delete tokens here.
      debugPrint('[SocketService] Socket refresh failed (non-terminal): $e');
    } finally {
      _authRefreshInFlight = false;
    }
  }
}
