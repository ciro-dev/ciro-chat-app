import 'dart:async';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:injectable/injectable.dart';

/// Wraps `geolocator` permission + position capture (FR-007), broadcasting
/// on significant movement (50m) OR a 30s heartbeat while sharing — R4.
///
/// Sharing keeps working while the app is in the background with the "while
/// using the app" permission only, because it always starts on the screen:
/// Android runs a foreground service of type location with a notification that
/// stays, iPhone uses the background mode `location` and shows the location
/// indicator. The app never asks for "Always".
@LazySingleton()
class MapLocationService {
  StreamSubscription<Position>? _positionSub;
  Timer? _heartbeatTimer;
  Position? _lastPosition;
  void Function(double longitude, double latitude)? _onPosition;

  static const _distanceFilterMeters = 50;
  static const _heartbeatInterval = Duration(seconds: 30);

  Future<bool> hasPermission() async {
    final permission = await Geolocator.checkPermission();
    return permission == LocationPermission.always ||
        permission == LocationPermission.whileInUse;
  }

  /// Requests foreground permission; returns `true` if granted (FR-007).
  /// Does not capture/send any coordinate until this resolves true.
  Future<bool> requestPermission() async {
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    return permission == LocationPermission.always ||
        permission == LocationPermission.whileInUse;
  }

  Future<Position?> getCurrentPosition() async {
    if (!await hasPermission()) return null;
    try {
      return await Geolocator.getCurrentPosition();
    } catch (_) {
      return null;
    }
  }

  /// Starts broadcasting position via [onPosition] on significant movement
  /// or the heartbeat interval, whichever first (FR-006) — and keeps doing
  /// so while the app is backgrounded (not killed), via a foreground service
  /// on Android and background location updates on iOS. Call it only while the
  /// app is on the screen: neither system lets it start from the background.
  Future<void> start(
    void Function(double longitude, double latitude) onPosition,
  ) async {
    if (!await hasPermission()) return;
    _onPosition = onPosition;
    await stop();

    _positionSub =
        Geolocator.getPositionStream(
          locationSettings: _backgroundCapableSettings(),
        ).listen((position) {
          _lastPosition = position;
          _onPosition?.call(position.longitude, position.latitude);
        });

    _heartbeatTimer = Timer.periodic(_heartbeatInterval, (_) {
      final position = _lastPosition;
      if (position != null) {
        _onPosition?.call(position.longitude, position.latitude);
      }
    });
  }

  LocationSettings _backgroundCapableSettings() {
    if (defaultTargetPlatform == TargetPlatform.android) {
      return AndroidSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: _distanceFilterMeters,
        // Required by Android for any location work to continue once the
        // app is backgrounded — shows the persistent notification the OS
        // mandates for an active foreground service.
        foregroundNotificationConfig: ForegroundNotificationConfig(
          notificationTitle: 'map_sharing.notification_title'.tr(),
          notificationText: 'map_sharing.notification_body'.tr(),
          notificationIcon: const AndroidResource(name: 'ic_notification'),
          setOngoing: true,
          enableWakeLock: true,
        ),
      );
    }
    if (defaultTargetPlatform == TargetPlatform.iOS) {
      return AppleSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: _distanceFilterMeters,
        allowBackgroundLocationUpdates: true,
        pauseLocationUpdatesAutomatically: false,
        showBackgroundLocationIndicator: true,
      );
    }
    return LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: _distanceFilterMeters,
    );
  }

  /// Stops broadcasting outright (explicit "Stop Sharing"), dropping the
  /// permission/last-known state so [resume] has nothing to pick back up —
  /// distinct from simply not being called while backgrounded, since the
  /// background-capable stream above is designed to keep running then.
  Future<void> stop() async {
    await _positionSub?.cancel();
    _positionSub = null;
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;
  }

  Future<void> resume() async {
    final callback = _onPosition;
    if (callback != null) await start(callback);
  }

  void dispose() {
    _positionSub?.cancel();
    _heartbeatTimer?.cancel();
    _onPosition = null;
  }
}
