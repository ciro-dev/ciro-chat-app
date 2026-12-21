import 'dart:async';

import 'package:ciro_chat_app/core/services/watch_session_service.dart';
import 'package:ciro_chat_app/core/theme/app_constants.dart';
import 'package:ciro_chat_app/features/auth/data/datasources/auth_local_data_source.dart';
import 'package:ciro_chat_app/features/family_allowance/data/datasources/allowance_local_data_source.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/family_state_model.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/family_role.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';

class MockApi extends Mock implements WatchSessionApi {}

class MockAuth extends Mock implements AuthLocalDataSource {}

class MockAllowanceLocal extends Mock implements AllowanceLocalDataSource {}

/// 026 (T165, research R8, contracts/watch-connectivity.md §1).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    // The app loads .env at startup; AppConstants.apiBaseUrl reads it.
    dotenv.loadFromString(envString: 'API_URL=https://api.example.test');
  });

  const channel = MethodChannel(WatchSessionService.channelName);
  late MockApi api;
  late MockAuth auth;
  late MockAllowanceLocal local;
  late WatchSessionService service;
  late List<String> log;
  late List<MethodCall> sent;

  // What the fake native side answers.
  var isSupported = true;
  var isPaired = true;
  var isInstalled = true;
  var pendingTokenRequest = false;
  var sendTokensResult = true;
  Object? nativeThrows;

  void role(FamilyRole value) => when(
    () => local.getFamilyState(),
  ).thenAnswer((_) async => FamilyStateModel(role: value));

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    api = MockApi();
    auth = MockAuth();
    local = MockAllowanceLocal();
    log = [];
    sent = [];
    isSupported = true;
    isPaired = true;
    isInstalled = true;
    pendingTokenRequest = false;
    sendTokensResult = true;
    nativeThrows = null;

    role(FamilyRole.child);
    when(() => auth.getUserId()).thenAnswer((_) async => 'child-1');
    when(() => api.createWatchSession()).thenAnswer((_) async {
      log.add('mint');
      return const WatchSessionTokens(
        accessToken: 'access-1',
        refreshToken: 'refresh-1',
      );
    });
    when(() => api.revokeWatchSession()).thenAnswer((_) async {
      log.add('DELETE');
    });

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          sent.add(call);
          log.add(call.method);
          final thrown = nativeThrows;
          if (thrown != null) throw thrown;
          switch (call.method) {
            case 'getState':
              // Native returns Map<Object?, Object?>: the service must cope.
              final state = pendingTokenRequest;
              pendingTokenRequest = false;
              return <Object?, Object?>{
                'isSupported': isSupported,
                'isPaired': isPaired,
                'isWatchAppInstalled': isInstalled,
                'isReachable': false,
                'activationState': 2,
                'pendingTokenRequest': state,
              };
            case 'sendTokens':
              return sendTokensResult;
            case 'clear':
            case 'sendRefreshHint':
              return true;
          }
          return null;
        });
    service = WatchSessionService(api, auth, local);
  });

  tearDown(() {
    service.detach();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Future<bool> flagSet() async => (await SharedPreferences.getInstance())
      .containsKey(WatchSessionService.mintedAtKey);

  Iterable<MethodCall> calls(String method) =>
      sent.where((c) => c.method == method);

  group('minting watch tokens', () {
    test(
      'mints and sends them when the role is child, the watch is paired with the app installed, and no flag is set',
      () async {
        await service.ensureWatchSession();

        verify(() => api.createWatchSession()).called(1);
        final args = Map<String, dynamic>.from(
          calls('sendTokens').single.arguments as Map,
        );
        expect(args, {
          'accessToken': 'access-1',
          'refreshToken': 'refresh-1',
          'userId': 'child-1',
          'apiBaseUrl': 'https://api.example.test',
        });
        expect(AppConstants.apiBaseUrl, 'https://api.example.test');
        expect(await flagSet(), isTrue);
      },
    );

    test(
      'the watchSessionMintedAt flag is a SharedPreferences value (a flag, not a credential)',
      () async {
        await service.ensureWatchSession();
        final prefs = await SharedPreferences.getInstance();
        expect(prefs.getInt(WatchSessionService.mintedAtKey), greaterThan(0));
        expect(WatchSessionService.mintedAtKey, 'watchSessionMintedAt');
      },
    );

    test('once minted on this install it does not mint again', () async {
      await service.ensureWatchSession();
      await service.ensureWatchSession();
      verify(() => api.createWatchSession()).called(1);
      expect(calls('sendTokens'), hasLength(1));
    });

    for (final other in [FamilyRole.parent, FamilyRole.none]) {
      test('never for role ${other.name}', () async {
        role(other);
        await service.ensureWatchSession();
        verifyNever(() => api.createWatchSession());
        expect(calls('sendTokens'), isEmpty);
        expect(await flagSet(), isFalse);
      });
    }

    test('not when the watch is not paired', () async {
      isPaired = false;
      await service.ensureWatchSession();
      verifyNever(() => api.createWatchSession());
    });

    test('not when the watch app is not installed', () async {
      isInstalled = false;
      await service.ensureWatchSession();
      verifyNever(() => api.createWatchSession());
      expect(await flagSet(), isFalse);
    });

    test(
      'Android / no WatchConnectivity: isSupported false means nothing is minted',
      () async {
        isSupported = false;
        await service.ensureWatchSession();
        verifyNever(() => api.createWatchSession());
      },
    );

    test('a missing native plugin is treated as "no watch"', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      await service.ensureWatchSession();
      verifyNever(() => api.createWatchSession());
      expect((await service.getState()).isSupported, isFalse);
    });

    test(
      'the flag is only set when the native side queued the tokens',
      () async {
        sendTokensResult = false;
        await service.ensureWatchSession();
        expect(await flagSet(), isFalse);
        sendTokensResult = true;
        await service.ensureWatchSession();
        expect(await flagSet(), isTrue);
      },
    );

    test(
      'a backend failure is swallowed (logged) and leaves no flag, so it is retried later',
      () async {
        when(() => api.createWatchSession()).thenThrow(Exception('offline'));
        await service.ensureWatchSession();
        expect(calls('sendTokens'), isEmpty);
        expect(await flagSet(), isFalse);
      },
    );

    test('two calls at once mint one session', () async {
      await Future.wait([
        service.ensureWatchSession(),
        service.ensureWatchSession(),
      ]);
      verify(() => api.createWatchSession()).called(1);
    });

    test('no user id means nothing is sent', () async {
      when(() => auth.getUserId()).thenAnswer((_) async => null);
      await service.ensureWatchSession();
      verifyNever(() => api.createWatchSession());
    });
  });

  group('native → Dart callbacks', () {
    test(
      'onWatchRequestedTokens for a child mints a fresh session even if one was minted before',
      () async {
        await service.ensureWatchSession();
        await service.handleNativeCall(
          const MethodCall('onWatchRequestedTokens'),
        );
        verify(() => api.createWatchSession()).called(2);
        expect(calls('sendTokens'), hasLength(2));
      },
    );

    test(
      'onWatchRequestedTokens for a non-child clears the watch and mints nothing',
      () async {
        role(FamilyRole.parent);
        await (await SharedPreferences.getInstance()).setInt(
          WatchSessionService.mintedAtKey,
          1,
        );
        await service.handleNativeCall(
          const MethodCall('onWatchRequestedTokens'),
        );
        verifyNever(() => api.createWatchSession());
        expect(calls('clear'), hasLength(1));
        expect(await flagSet(), isFalse);
      },
    );

    test(
      'onWatchStateChanged mints once when the watch app was just installed for a child',
      () async {
        isInstalled = false;
        await service.ensureWatchSession();
        verifyNever(() => api.createWatchSession());

        isInstalled = true;
        await service.handleNativeCall(
          const MethodCall('onWatchStateChanged', <Object?, Object?>{
            'isSupported': true,
            'isPaired': true,
            'isWatchAppInstalled': true,
            'isReachable': false,
          }),
        );
        verify(() => api.createWatchSession()).called(1);
      },
    );

    test(
      'onWatchStateChanged does nothing while the app is still not installed',
      () async {
        await service.handleNativeCall(
          const MethodCall('onWatchStateChanged', <Object?, Object?>{
            'isSupported': true,
            'isPaired': true,
            'isWatchAppInstalled': false,
          }),
        );
        verifyNever(() => api.createWatchSession());
      },
    );

    test(
      'attach answers a token request the watch made while Dart was not listening',
      () async {
        pendingTokenRequest = true;
        await service.attach();
        verify(() => api.createWatchSession()).called(1);
      },
    );

    test('attach is idempotent', () async {
      await service.attach();
      await service.attach();
      expect(calls('getState'), hasLength(2));
    });
  });

  group('refresh hint', () {
    test('goes to the watch once a session was minted', () async {
      await service.ensureWatchSession();
      await service.sendRefreshHint('c1', 45);
      final args = Map<String, dynamic>.from(
        calls('sendRefreshHint').single.arguments as Map,
      );
      expect(args, {'childId': 'c1', 'rev': 45});
    });

    test('is not sent when no watch session was ever minted', () async {
      await service.sendRefreshHint('c1', 45);
      expect(calls('sendRefreshHint'), isEmpty);
    });
  });

  group('revokeAndClear (logout V-A step 5)', () {
    test(
      'DELETE the watch session, then clear the watch, then delete the flag — in that order',
      () async {
        await service.ensureWatchSession();
        log.clear();
        await service.revokeAndClear();
        expect(log, ['DELETE', 'clear']);
        expect(await flagSet(), isFalse);
      },
    );

    test(
      'the DELETE has a 3 second timeout, after which logout continues with clear',
      () async {
        await service.ensureWatchSession();
        expect(WatchSessionService.revokeTimeout, const Duration(seconds: 3));
        when(
          () => api.revokeWatchSession(),
        ).thenAnswer((_) => Completer<void>().future);
        log.clear();
        final started = DateTime.now();
        await service.revokeAndClear();
        final took = DateTime.now().difference(started);
        expect(took, greaterThanOrEqualTo(const Duration(seconds: 3)));
        expect(took, lessThan(const Duration(seconds: 6)));
        expect(log, ['clear']);
        expect(await flagSet(), isFalse);
      },
      timeout: const Timeout(Duration(seconds: 15)),
    );

    test(
      'a failed DELETE is logged, never thrown, and the watch is still cleared',
      () async {
        await service.ensureWatchSession();
        when(
          () => api.revokeWatchSession(),
        ).thenThrow(Exception('network down'));
        await expectLater(service.revokeAndClear(), completes);
        expect(calls('clear'), hasLength(1));
        expect(await flagSet(), isFalse);
      },
    );

    test('even a native failure never blocks logout', () async {
      await service.ensureWatchSession();
      nativeThrows = PlatformException(code: 'watch_send_failed');
      await expectLater(service.revokeAndClear(), completes);
    });

    test(
      'works on Android (no native plugin): it still revokes server-side and never throws',
      () async {
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
        await expectLater(service.revokeAndClear(), completes);
        verify(() => api.revokeWatchSession()).called(1);
      },
    );
  });

  test(
    'clear wipes the watch and the flag without calling the server (the server already revoked it on unlink)',
    () async {
      await service.ensureWatchSession();
      await service.clear();
      verifyNever(() => api.revokeWatchSession());
      expect(calls('clear'), hasLength(1));
      expect(await flagSet(), isFalse);
    },
  );

  test('after clear a new login on the same install can mint again', () async {
    await service.ensureWatchSession();
    await service.clear();
    await service.ensureWatchSession();
    verify(() => api.createWatchSession()).called(2);
  });

  test('WatchState reads the native map and defaults to unsupported', () {
    expect(WatchState.fromChannel(null).isSupported, isFalse);
    final state = WatchState.fromChannel(<Object?, Object?>{
      'isSupported': true,
      'isPaired': true,
      'isWatchAppInstalled': true,
      'isReachable': true,
    });
    expect(state.canReceiveTokens, isTrue);
    expect(state.isReachable, isTrue);
    expect(
      WatchState.fromChannel(<Object?, Object?>{
        'isSupported': true,
        'isPaired': true,
      }).canReceiveTokens,
      isFalse,
    );
  });
}
