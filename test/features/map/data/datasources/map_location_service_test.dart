import 'package:ciro_chat_app/features/map/data/datasources/map_location_service.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:mocktail/mocktail.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';

class _MockGeolocator extends Mock
    with MockPlatformInterfaceMixin
    implements GeolocatorPlatform {}

/// P9: sharing goes on in the background with the "while using the app"
/// permission only, so the stream itself must be made for the background.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _MockGeolocator geolocator;
  late MapLocationService service;
  late GeolocatorPlatform original;

  setUp(() {
    original = GeolocatorPlatform.instance;
    geolocator = _MockGeolocator();
    GeolocatorPlatform.instance = geolocator;
    when(
      () => geolocator.checkPermission(),
    ).thenAnswer((_) async => LocationPermission.whileInUse);
    when(
      () => geolocator.getPositionStream(
        locationSettings: any(named: 'locationSettings'),
      ),
    ).thenAnswer((_) => const Stream.empty());
    service = MapLocationService();
  });

  tearDown(() {
    debugDefaultTargetPlatformOverride = null;
    GeolocatorPlatform.instance = original;
  });

  Future<LocationSettings> settingsOn(TargetPlatform platform) async {
    debugDefaultTargetPlatformOverride = platform;
    await service.start((_, _) {});
    await service.stop();
    return verify(
          () => geolocator.getPositionStream(
            locationSettings: captureAny(named: 'locationSettings'),
          ),
        ).captured.single
        as LocationSettings;
  }

  test('iPhone: background updates with the location indicator', () async {
    final settings = await settingsOn(TargetPlatform.iOS) as AppleSettings;
    expect(settings.allowBackgroundLocationUpdates, isTrue);
    expect(settings.showBackgroundLocationIndicator, isTrue);
    expect(settings.pauseLocationUpdatesAutomatically, isFalse);
  });

  test(
    'Android: a foreground service with a notification that stays',
    () async {
      final settings =
          await settingsOn(TargetPlatform.android) as AndroidSettings;
      final notification = settings.foregroundNotificationConfig!;
      expect(notification.setOngoing, isTrue);
      expect(notification.notificationIcon.name, 'ic_notification');
      expect(notification.notificationIcon.defType, 'drawable');
    },
  );

  test('"while using the app" is enough, nothing more is asked', () async {
    expect(await service.requestPermission(), isTrue);
    verifyNever(() => geolocator.requestPermission());
  });
}
