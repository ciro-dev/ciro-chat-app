import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:injectable/injectable.dart';

import '../../features/family_allowance/domain/entities/allowance_request.dart';
import '../../features/family_allowance/domain/repositories/allowance_requests_repository.dart';
import '../routing/app_router.dart';

/// A parent's tap on "Approve" or "Decline" in a request notification.
class NotificationAction extends Equatable {
  final String actionId;
  final String requestId;
  final String childId;

  const NotificationAction({
    required this.actionId,
    required this.requestId,
    required this.childId,
  });

  static const String approveFull = 'APPROVE_FULL';
  static const String decline = 'DECLINE';

  /// Maps cross the channel as `Map<Object?, Object?>`: `is Map` + `Map.from`.
  static NotificationAction? fromChannel(Object? value) {
    if (value is! Map) return null;
    final map = Map<String, dynamic>.from(value);
    final actionId = map['actionId']?.toString() ?? '';
    final requestId = map['requestId']?.toString() ?? '';
    if (requestId.isEmpty || (actionId != approveFull && actionId != decline))
      return null;
    return NotificationAction(
      actionId: actionId,
      requestId: requestId,
      childId: map['childId']?.toString() ?? '',
    );
  }

  @override
  List<Object?> get props => [actionId, requestId, childId];
}

/// Answers a child's request straight from the notification (FR-053).
///
/// iOS already demanded Face ID or the passcode before it ran the action
/// (`authenticationRequired`), so this does NOT prompt again (FR-014). It
/// approves the request in full, or declines it. If the request was answered
/// elsewhere meanwhile (409), or anything else goes wrong, it opens the request
/// sheet so the parent sees the real state. Android notifications have no
/// action buttons: a tap opens the sheet (spec FR-053).
@lazySingleton
class NotificationActionService {
  NotificationActionService(this._requests);

  final AllowanceRequestsRepository _requests;

  static const String channelName = 'ciro/notification_actions';
  static const MethodChannel _channel = MethodChannel(channelName);

  /// Where the request sheet opens; the app wires the real router, tests a spy.
  @visibleForTesting
  void Function(String route)? navigate;

  bool _attached = false;
  bool _pendingTaken = false;

  /// Starts listening (warm app) and, once per process, collects actions that
  /// were tapped while the app was not running. Call after auth is verified.
  Future<void> start() async {
    if (!_attached) {
      _attached = true;
      _channel.setMethodCallHandler(_onNativeCall);
    }
    if (_pendingTaken) return;
    _pendingTaken = true;
    try {
      final raw = await _channel.invokeMethod<Object?>('takePendingActions');
      if (raw is List) {
        for (final item in raw) {
          final action = NotificationAction.fromChannel(item);
          if (action != null) await handle(action);
        }
      }
    } on MissingPluginException {
      // Android: no action buttons, nothing buffered.
    } catch (e) {
      debugPrint('[NotificationAction] takePendingActions failed: $e');
    }
  }

  void stop() {
    if (!_attached) return;
    _attached = false;
    _pendingTaken = false;
    _channel.setMethodCallHandler(null);
  }

  Future<Object?> _onNativeCall(MethodCall call) async {
    if (call.method == 'onAction') {
      final action = NotificationAction.fromChannel(call.arguments);
      if (action != null) await handle(action);
    }
    return null;
  }

  @visibleForTesting
  Future<void> handle(NotificationAction action) async {
    try {
      final request = await _loadRequest(action.requestId);
      if (request == null) {
        _openSheet(action.requestId);
        return;
      }
      if (request.status != RequestStatus.pending) {
        _openSheet(action.requestId);
        return;
      }
      final result = action.actionId == NotificationAction.approveFull
          ? (await _requests.approve(
              action.requestId,
              request.amount,
            )).map((_) => true)
          : (await _requests.decline(action.requestId)).map((_) => true);
      // A 409 (answered elsewhere), insufficient funds or any other failure:
      // show the real state in the sheet.
      if (result.isLeft()) _openSheet(action.requestId);
    } catch (e) {
      debugPrint('[NotificationAction] ${action.actionId} failed: $e');
      _openSheet(action.requestId);
    }
  }

  /// The cached request, or the parent's pending list when it is not cached yet.
  Future<AllowanceRequest?> _loadRequest(String requestId) async {
    final cached = await _requests.getCachedRequest(requestId);
    if (cached != null) return cached;
    await _requests.refreshForParent(pending: true);
    return _requests.getCachedRequest(requestId);
  }

  void _openSheet(String requestId) {
    final route = AppRouterName.walletRequestPath(requestId);
    final go = navigate ?? (String r) => appRouter.push(r);
    go(route);
  }
}
