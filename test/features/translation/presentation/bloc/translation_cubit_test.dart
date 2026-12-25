import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:mocktail/mocktail.dart';

import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/features/translation/domain/entities/caption.dart';
import 'package:ciro_chat_app/features/translation/domain/entities/translation_subscription.dart';
import 'package:ciro_chat_app/features/translation/domain/repositories/translation_repository.dart';
import 'package:ciro_chat_app/features/translation/presentation/bloc/translation_cubit.dart';
import 'package:ciro_chat_app/features/translation/presentation/bloc/translation_state.dart';

import '../../consent_stub.dart';

class MockTranslationRepository extends Mock implements TranslationRepository {}

class MockRoom extends Mock implements Room {}

void main() {
  setUpAll(() => registerFallbackValue(TranslationMode.captions));

  late MockTranslationRepository repo;
  late MockRoom room;
  late FakeConsent consent;
  late ValueNotifier<Set<String>> translatedRooms;
  late StreamController<Caption> captionController;

  void Function(String speakerId, String targetLanguage, int remainingSeconds)?
  onSubscribed;
  void Function(String speakerId, String reason)? onDenied;
  void Function(String speakerId, String reason, bool transient)? onUnavailable;
  void Function(String speakerId, int remainingSeconds)? onCreditsLow;
  void Function(String speakerId)? onCreditsExhausted;
  void Function()? reconnectListener;

  Caption caption({
    required String speakerId,
    required String text,
    CaptionType type = CaptionType.interim,
    String targetLanguage = 'en',
    String segmentId = 'seg-1',
    required int seq,
  }) {
    return Caption(
      speakerId: speakerId,
      text: text,
      type: type,
      sourceLanguage: 'es',
      targetLanguage: targetLanguage,
      segmentId: segmentId,
      seq: seq,
      ts: seq * 100,
    );
  }

  setUp(() {
    repo = MockTranslationRepository();
    room = MockRoom();
    consent = FakeConsent();
    translatedRooms = ValueNotifier(const {});
    when(() => repo.translatedRooms).thenReturn(translatedRooms);
    captionController = StreamController<Caption>.broadcast();

    onSubscribed = null;
    onDenied = null;
    onUnavailable = null;
    onCreditsLow = null;
    onCreditsExhausted = null;
    reconnectListener = null;

    when(
      () => repo.attachRoom(room),
    ).thenAnswer((_) => captionController.stream);

    when(
      () => repo.subscribe(
        roomId: any(named: 'roomId'),
        speakerId: any(named: 'speakerId'),
        targetLanguage: any(named: 'targetLanguage'),
        mode: any(named: 'mode'),
      ),
    ).thenReturn(const Right(unit));
    when(
      () => repo.unsubscribe(
        roomId: any(named: 'roomId'),
        speakerId: any(named: 'speakerId'),
      ),
    ).thenReturn(const Right(unit));
    when(
      () => repo.changeLanguage(
        roomId: any(named: 'roomId'),
        speakerId: any(named: 'speakerId'),
        targetLanguage: any(named: 'targetLanguage'),
        mode: any(named: 'mode'),
      ),
    ).thenReturn(const Right(unit));

    when(() => repo.onSubscribed = any()).thenAnswer((inv) {
      onSubscribed =
          inv.positionalArguments.first as void Function(String, String, int)?;
      return null;
    });
    when(() => repo.onUnsubscribed = any()).thenAnswer((_) => null);
    when(() => repo.onDenied = any()).thenAnswer((inv) {
      onDenied =
          inv.positionalArguments.first as void Function(String, String)?;
      return null;
    });
    when(() => repo.onUnavailable = any()).thenAnswer((inv) {
      onUnavailable =
          inv.positionalArguments.first as void Function(String, String, bool)?;
      return null;
    });
    when(() => repo.onCreditsLow = any()).thenAnswer((inv) {
      onCreditsLow =
          inv.positionalArguments.first as void Function(String, int)?;
      return null;
    });
    when(() => repo.onCreditsExhausted = any()).thenAnswer((inv) {
      onCreditsExhausted =
          inv.positionalArguments.first as void Function(String)?;
      return null;
    });
    when(() => repo.addReconnectListener(any())).thenAnswer((inv) {
      reconnectListener = inv.positionalArguments.first as void Function();
    });
    when(() => repo.removeReconnectListener(any())).thenReturn(null);
  });

  tearDown(() {
    captionController.close();
  });

  TranslationCubit build() => TranslationCubit(repo, consent);

  group('caption ingestion (T015)', () {
    blocTest<TranslationCubit, TranslationState>(
      'in-order interim updates apply to captionNotifier(speakerId)',
      build: build,
      seed: () => const TranslationState(
        subscriptions: {
          'sp1': TranslationSubscription(
            speakerId: 'sp1',
            targetLanguage: 'en',
            status: TranslationStatus.active,
          ),
        },
      ),
      act: (cubit) async {
        cubit.attachRoom(room, roomId: 'room1');
        captionController.add(caption(speakerId: 'sp1', text: 'Hello', seq: 1));
        await Future<void>.delayed(Duration.zero);
        captionController.add(
          caption(speakerId: 'sp1', text: 'Hello there', seq: 2),
        );
        await Future<void>.delayed(Duration.zero);
      },
      expect: () => const <TranslationState>[],
      verify: (cubit) {
        final value = cubit.captionNotifier('sp1').value;
        expect(value?.text, 'Hello there');
        expect(value?.seq, 2);
      },
    );

    blocTest<TranslationCubit, TranslationState>(
      'a final caption freezes the segment and a later lower-seq interim is dropped',
      build: build,
      seed: () => const TranslationState(
        subscriptions: {
          'sp1': TranslationSubscription(
            speakerId: 'sp1',
            targetLanguage: 'en',
            status: TranslationStatus.active,
          ),
        },
      ),
      act: (cubit) async {
        cubit.attachRoom(room, roomId: 'room1');
        captionController.add(
          caption(speakerId: 'sp1', text: 'partial', seq: 1),
        );
        await Future<void>.delayed(Duration.zero);
        captionController.add(
          caption(
            speakerId: 'sp1',
            text: 'final text.',
            seq: 2,
            type: CaptionType.final_,
          ),
        );
        await Future<void>.delayed(Duration.zero);
        captionController.add(
          caption(speakerId: 'sp1', text: 'stale partial', seq: 1),
        );
        await Future<void>.delayed(Duration.zero);
      },
      expect: () => const <TranslationState>[],
      verify: (cubit) {
        final value = cubit.captionNotifier('sp1').value;
        expect(value?.text, 'final text.');
        expect(value?.type, CaptionType.final_);
      },
    );

    blocTest<TranslationCubit, TranslationState>(
      'a lower-seq interim for an already higher-seq segment is dropped',
      build: build,
      seed: () => const TranslationState(
        subscriptions: {
          'sp1': TranslationSubscription(
            speakerId: 'sp1',
            targetLanguage: 'en',
            status: TranslationStatus.active,
          ),
        },
      ),
      act: (cubit) async {
        cubit.attachRoom(room, roomId: 'room1');
        captionController.add(caption(speakerId: 'sp1', text: 'five', seq: 5));
        await Future<void>.delayed(Duration.zero);
        captionController.add(caption(speakerId: 'sp1', text: 'three', seq: 3));
        await Future<void>.delayed(Duration.zero);
      },
      expect: () => const <TranslationState>[],
      verify: (cubit) {
        final value = cubit.captionNotifier('sp1').value;
        expect(value?.text, 'five');
        expect(value?.seq, 5);
      },
    );

    blocTest<TranslationCubit, TranslationState>(
      'a new segmentId always starts a new line',
      build: build,
      seed: () => const TranslationState(
        subscriptions: {
          'sp1': TranslationSubscription(
            speakerId: 'sp1',
            targetLanguage: 'en',
            status: TranslationStatus.active,
          ),
        },
      ),
      act: (cubit) async {
        cubit.attachRoom(room, roomId: 'room1');
        captionController.add(
          caption(
            speakerId: 'sp1',
            text: 'first segment final',
            seq: 5,
            segmentId: 'seg-1',
            type: CaptionType.final_,
          ),
        );
        await Future<void>.delayed(Duration.zero);
        captionController.add(
          caption(
            speakerId: 'sp1',
            text: 'second segment',
            seq: 1,
            segmentId: 'seg-2',
          ),
        );
        await Future<void>.delayed(Duration.zero);
      },
      expect: () => const <TranslationState>[],
      verify: (cubit) {
        final value = cubit.captionNotifier('sp1').value;
        expect(value?.text, 'second segment');
        expect(value?.segmentId, 'seg-2');
      },
    );

    blocTest<TranslationCubit, TranslationState>(
      'latestActiveCaption tracks the most recent accepted caption across subscribed speakers',
      build: build,
      seed: () => const TranslationState(
        subscriptions: {
          'sp1': TranslationSubscription(
            speakerId: 'sp1',
            targetLanguage: 'en',
            status: TranslationStatus.active,
          ),
          'sp2': TranslationSubscription(
            speakerId: 'sp2',
            targetLanguage: 'en',
            status: TranslationStatus.active,
          ),
        },
      ),
      act: (cubit) async {
        cubit.attachRoom(room, roomId: 'room1');
        captionController.add(
          caption(speakerId: 'sp1', text: 'from sp1', seq: 1),
        );
        await Future<void>.delayed(Duration.zero);
        captionController.add(
          caption(
            speakerId: 'sp2',
            text: 'from sp2',
            seq: 1,
            segmentId: 'seg-x',
          ),
        );
        await Future<void>.delayed(Duration.zero);
        // Mismatched targetLanguage — dropped, latestActiveCaption stays on sp2.
        captionController.add(
          caption(
            speakerId: 'sp1',
            text: 'wrong lang',
            seq: 2,
            targetLanguage: 'fr',
          ),
        );
        await Future<void>.delayed(Duration.zero);
      },
      expect: () => const <TranslationState>[],
      verify: (cubit) {
        expect(cubit.captionNotifier('sp2').value?.speakerId, 'sp2');
        expect(cubit.captionNotifier('sp2').value?.text, 'from sp2');
      },
    );
  });

  group('subscription lifecycle (T024)', () {
    blocTest<TranslationCubit, TranslationState>(
      'subscribe() -> pending, then translation:subscribed -> active',
      build: build,
      act: (cubit) {
        cubit.attachRoom(room, roomId: 'room1');
        cubit.subscribe(speakerId: 'sp1', targetLanguage: 'en');
        onSubscribed?.call('sp1', 'en', 120);
      },
      expect: () => [
        isA<TranslationState>().having(
          (s) => s.subscriptions['sp1']?.status,
          'sp1 status',
          TranslationStatus.pending,
        ),
        isA<TranslationState>().having(
          (s) => s.subscriptions['sp1']?.status,
          'sp1 status',
          TranslationStatus.active,
        ),
      ],
      verify: (_) {
        verify(
          () => repo.subscribe(
            roomId: 'room1',
            speakerId: 'sp1',
            targetLanguage: 'en',
            mode: TranslationMode.captions,
          ),
        ).called(1);
      },
    );

    blocTest<TranslationCubit, TranslationState>(
      'translation:denied -> denied',
      build: build,
      act: (cubit) {
        cubit.attachRoom(room, roomId: 'room1');
        cubit.subscribe(speakerId: 'sp1', targetLanguage: 'en');
        onDenied?.call('sp1', 'insufficient_credits');
      },
      expect: () => [
        isA<TranslationState>().having(
          (s) => s.subscriptions['sp1']?.status,
          'sp1 status',
          TranslationStatus.pending,
        ),
        isA<TranslationState>()
            .having(
              (s) => s.subscriptions['sp1']?.status,
              'sp1 status',
              TranslationStatus.denied,
            )
            .having(
              (s) => s.subscriptions['sp1']?.deniedReason,
              'sp1 deniedReason',
              'insufficient_credits',
            ),
      ],
    );

    blocTest<TranslationCubit, TranslationState>(
      'active -> translation_unavailable -> unavailable',
      build: build,
      act: (cubit) {
        cubit.attachRoom(room, roomId: 'room1');
        cubit.subscribe(speakerId: 'sp1', targetLanguage: 'en');
        onSubscribed?.call('sp1', 'en', 120);
        onUnavailable?.call('sp1', 'service_outage', true);
      },
      expect: () => [
        isA<TranslationState>().having(
          (s) => s.subscriptions['sp1']?.status,
          'sp1 status',
          TranslationStatus.pending,
        ),
        isA<TranslationState>().having(
          (s) => s.subscriptions['sp1']?.status,
          'sp1 status',
          TranslationStatus.active,
        ),
        isA<TranslationState>()
            .having(
              (s) => s.subscriptions['sp1']?.status,
              'sp1 status',
              TranslationStatus.unavailable,
            )
            .having(
              (s) => s.subscriptions['sp1']?.unavailableReason,
              'sp1 unavailableReason',
              'service_outage',
            ),
      ],
    );

    blocTest<TranslationCubit, TranslationState>(
      'changeLanguage() re-enters pending then active with the new language',
      build: build,
      act: (cubit) {
        cubit.attachRoom(room, roomId: 'room1');
        cubit.subscribe(speakerId: 'sp1', targetLanguage: 'en');
        onSubscribed?.call('sp1', 'en', 120);
        cubit.changeLanguage(speakerId: 'sp1', targetLanguage: 'ar');
        onSubscribed?.call('sp1', 'ar', 100);
      },
      expect: () => [
        isA<TranslationState>()
            .having(
              (s) => s.subscriptions['sp1']?.status,
              'status',
              TranslationStatus.pending,
            )
            .having(
              (s) => s.subscriptions['sp1']?.targetLanguage,
              'targetLanguage',
              'en',
            ),
        isA<TranslationState>()
            .having(
              (s) => s.subscriptions['sp1']?.status,
              'status',
              TranslationStatus.active,
            )
            .having(
              (s) => s.subscriptions['sp1']?.targetLanguage,
              'targetLanguage',
              'en',
            ),
        isA<TranslationState>()
            .having(
              (s) => s.subscriptions['sp1']?.status,
              'status',
              TranslationStatus.pending,
            )
            .having(
              (s) => s.subscriptions['sp1']?.targetLanguage,
              'targetLanguage',
              'ar',
            ),
        isA<TranslationState>()
            .having(
              (s) => s.subscriptions['sp1']?.status,
              'status',
              TranslationStatus.active,
            )
            .having(
              (s) => s.subscriptions['sp1']?.targetLanguage,
              'targetLanguage',
              'ar',
            ),
      ],
      verify: (_) {
        verify(
          () => repo.changeLanguage(
            roomId: 'room1',
            speakerId: 'sp1',
            targetLanguage: 'ar',
            mode: TranslationMode.captions,
          ),
        ).called(1);
      },
    );

    test(
      'unsubscribe() -> off, removing the entry and disposing the caption notifier',
      () async {
        final cubit = build();
        cubit.attachRoom(room, roomId: 'room1');
        cubit.subscribe(speakerId: 'sp1', targetLanguage: 'en');
        onSubscribed?.call('sp1', 'en', 120);

        final notifier = cubit.captionNotifier('sp1');
        captionController.add(caption(speakerId: 'sp1', text: 'hi', seq: 1));
        await Future<void>.delayed(Duration.zero);
        expect(notifier.value?.text, 'hi');

        cubit.unsubscribe('sp1');

        expect(cubit.state.subscriptions.containsKey('sp1'), isFalse);
        expect(() => notifier.addListener(() {}), throwsFlutterError);
        expect(cubit.captionNotifier('sp1'), isNot(same(notifier)));

        verify(
          () => repo.unsubscribe(roomId: 'room1', speakerId: 'sp1'),
        ).called(1);

        await cubit.close();
      },
    );

    test(
      'close() unsubscribes every pending/active/unavailable speaker and disposes notifiers',
      () async {
        final cubit = build();
        cubit.attachRoom(room, roomId: 'room1');

        cubit.subscribe(speakerId: 'sp1', targetLanguage: 'en');
        onSubscribed?.call('sp1', 'en', 120); // active

        cubit.subscribe(speakerId: 'sp2', targetLanguage: 'en'); // pending

        cubit.subscribe(speakerId: 'sp3', targetLanguage: 'en');
        onDenied?.call('sp3', 'insufficient_credits'); // denied — not live

        final sp1Notifier = cubit.captionNotifier('sp1');

        await cubit.close();

        verify(
          () => repo.unsubscribe(roomId: 'room1', speakerId: 'sp1'),
        ).called(1);
        verify(
          () => repo.unsubscribe(roomId: 'room1', speakerId: 'sp2'),
        ).called(1);
        verifyNever(() => repo.unsubscribe(roomId: 'room1', speakerId: 'sp3'));

        expect(() => sp1Notifier.addListener(() {}), throwsFlutterError);
      },
    );

    test(
      'FR-016: reconnect re-subscribes pending/active speakers with their last-selected language',
      () async {
        final cubit = build();
        cubit.attachRoom(room, roomId: 'room1');

        cubit.subscribe(speakerId: 'sp1', targetLanguage: 'en');
        onSubscribed?.call('sp1', 'en', 120); // active

        cubit.subscribe(speakerId: 'sp2', targetLanguage: 'fr'); // pending

        clearInteractions(repo);

        reconnectListener?.call();

        expect(
          cubit.state.subscriptions['sp1']?.status,
          TranslationStatus.pending,
        );
        expect(
          cubit.state.subscriptions['sp2']?.status,
          TranslationStatus.pending,
        );

        verify(
          () => repo.subscribe(
            roomId: 'room1',
            speakerId: 'sp1',
            targetLanguage: 'en',
            mode: TranslationMode.captions,
          ),
        ).called(1);
        verify(
          () => repo.subscribe(
            roomId: 'room1',
            speakerId: 'sp2',
            targetLanguage: 'fr',
            mode: TranslationMode.captions,
          ),
        ).called(1);

        await cubit.close();
      },
    );
  });

  group('balance and refusals', () {
    late TranslationCubit cubit;
    late List<TranslationSideEvent> events;

    setUp(() {
      cubit = build()..attachRoom(room, roomId: 'room1');
      events = [];
      cubit.sideEvents.listen(events.add);
    });
    tearDown(() => cubit.close());

    void start() {
      cubit.subscribe(speakerId: 'sp1', targetLanguage: 'en');
      onSubscribed?.call('sp1', 'en', 600);
    }

    TranslationSubscription? sub() => cubit.state.subscriptions['sp1'];

    test('translation:subscribed brings the seconds left', () {
      start();
      expect(cubit.state.remainingSeconds, 600);
    });

    test('credits_low keeps translating and tells the user', () async {
      start();
      onCreditsLow?.call('sp1', 60);
      await pumpEventQueue();

      expect(sub()?.isOn, isTrue);
      expect(cubit.state.remainingSeconds, 60);
      expect((events.single as TranslationCreditsLow).remainingSeconds, 60);
    });

    test(
      'credits_exhausted turns translation off and clears captions',
      () async {
        start();
        captionController.add(caption(speakerId: 'sp1', text: 'Hi', seq: 1));
        await pumpEventQueue();
        expect(cubit.transcriptList.value, hasLength(1));

        onCreditsExhausted?.call('sp1');
        await pumpEventQueue();

        expect(sub()?.isOn, isFalse);
        expect(cubit.state.remainingSeconds, 0);
        expect(cubit.captionNotifier('sp1').value, isNull);
        expect(cubit.transcriptList.value, isEmpty);
        expect(events.single, isA<TranslationCreditsExhausted>());
      },
    );

    test('credit events of a call on another device are ignored', () async {
      onCreditsLow?.call('someone', 60);
      onCreditsExhausted?.call('someone');
      await pumpEventQueue();

      expect(events, isEmpty);
      expect(cubit.state, const TranslationState());
    });

    test('a refused translation is off, and can be tried again', () async {
      cubit.subscribe(speakerId: 'sp1', targetLanguage: 'en');
      onDenied?.call('sp1', 'insufficient_credits');
      await pumpEventQueue();

      expect(sub()?.isOn, isFalse);
      expect(
        (events.single as TranslationRefused).reason,
        'insufficient_credits',
      );
      // Nothing was running on the server, so there is nothing to end.
      verifyNever(() => repo.unsubscribe(roomId: 'room1', speakerId: 'sp1'));

      cubit.subscribe(speakerId: 'sp1', targetLanguage: 'en');
      expect(sub()?.status, TranslationStatus.pending);
    });

    test('a refused language change ends the old, charged translation', () {
      start();
      cubit.changeLanguage(speakerId: 'sp1', targetLanguage: 'fr');
      onDenied?.call('sp1', 'unsupported_language');

      expect(sub()?.isOn, isFalse);
      verify(
        () => repo.unsubscribe(roomId: 'room1', speakerId: 'sp1'),
      ).called(1);
    });

    test('refreshBalance reads the balance and ignores a failure', () async {
      when(repo.remainingSeconds).thenAnswer((_) async => const Right(90));
      await cubit.refreshBalance();
      expect(cubit.state.remainingSeconds, 90);

      when(
        repo.remainingSeconds,
      ).thenAnswer((_) async => const Left(SocketFailure()));
      await cubit.refreshBalance();
      expect(cubit.state.remainingSeconds, 90);
    });

    test('server events after the call ended do nothing', () async {
      start();
      await cubit.close();

      onCreditsLow?.call('sp1', 10);
      onCreditsExhausted?.call('sp1');
      onDenied?.call('sp1', 'insufficient_credits');
      onSubscribed?.call('sp1', 'en', 5);
      onUnavailable?.call('sp1', 'service_outage', true);
    });
  });

  group('text or voice', () {
    const voice = 'translation-voice:sp1:ar';
    late TranslationCubit cubit;

    setUp(() => cubit = build()..attachRoom(room, roomId: 'room1'));
    tearDown(() => cubit.close());

    void startVoice() {
      cubit.subscribe(
        speakerId: 'sp1',
        targetLanguage: 'ar',
        mode: TranslationMode.voice,
      );
      (onSubscribed as Function)(
        'sp1',
        'ar',
        600,
        mode: TranslationMode.voice,
        voiceIdentity: voice,
        model: 'model-x',
      );
    }

    void verifyVoice(String? identity) =>
        verify(() => repo.setTranslatedVoice('sp1', identity)).called(1);

    void verifySent(TranslationMode mode) => verify(
      () => repo.subscribe(
        roomId: 'room1',
        speakerId: 'sp1',
        targetLanguage: 'ar',
        mode: mode,
      ),
    ).called(1);

    test('text leaves the voice of the speaker alone', () {
      cubit.subscribe(speakerId: 'sp1', targetLanguage: 'ar');
      onSubscribed?.call('sp1', 'ar', 600);
      verifySent(TranslationMode.captions);
      verifyNever(() => repo.setTranslatedVoice(any(), any()));
    });

    test('voice replaces the speaker once the server confirms it', () {
      cubit.subscribe(
        speakerId: 'sp1',
        targetLanguage: 'ar',
        mode: TranslationMode.voice,
      );
      verifySent(TranslationMode.voice);
      verifyNever(() => repo.setTranslatedVoice(any(), any()));
      clearInteractions(repo);

      startVoice();
      verifyVoice(voice);
      expect(cubit.state.subscriptions['sp1']?.model, 'model-x');
    });

    test('a server without voice mode answers with text', () {
      cubit.subscribe(
        speakerId: 'sp1',
        targetLanguage: 'ar',
        mode: TranslationMode.voice,
      );
      onSubscribed?.call('sp1', 'ar', 600);
      expect(cubit.state.subscriptions['sp1']?.mode, TranslationMode.captions);
    });

    for (final (name, end) in <(String, void Function())>[
      ('switched off', () => cubit.unsubscribe('sp1')),
      ('refused', () => onDenied?.call('sp1', 'voice_not_supported')),
      ('unavailable', () => onUnavailable?.call('sp1', 'service_outage', true)),
      ('out of minutes', () => onCreditsExhausted?.call('sp1')),
      ('the speaker left', () => cubit.removeSpeaker('sp1')),
      (
        'a new language is on its way',
        () {
          cubit.changeLanguage(
            speakerId: 'sp1',
            targetLanguage: 'fr',
            mode: TranslationMode.voice,
          );
        },
      ),
      ('the call ended', () => cubit.close()),
    ]) {
      test('the own voice is back: $name', () {
        startVoice();
        clearInteractions(repo);
        end();
        verifyVoice(null);
      });
    }

    test('a reconnect asks for voice again, not for text', () {
      startVoice();
      clearInteractions(repo);
      reconnectListener?.call();
      verifySent(TranslationMode.voice);
    });

    test('a retry after silence asks for voice again', () {
      fakeAsync((async) {
        startVoice();
        clearInteractions(repo);
        onUnavailable?.call('sp1', 'language_undetected', true);
        async.elapse(const Duration(seconds: 3));
        verifySent(TranslationMode.voice);
      });
    });

    test('switching between text and voice changes the running one', () {
      cubit.subscribe(speakerId: 'sp1', targetLanguage: 'ar');
      onSubscribed?.call('sp1', 'ar', 600);
      cubit.changeLanguage(
        speakerId: 'sp1',
        targetLanguage: 'ar',
        mode: TranslationMode.voice,
      );
      verify(
        () => repo.changeLanguage(
          roomId: 'room1',
          speakerId: 'sp1',
          targetLanguage: 'ar',
          mode: TranslationMode.voice,
        ),
      ).called(1);
    });
  });

  group('consent (P8)', () {
    late TranslationCubit cubit;

    setUp(() {
      cubit = build()..attachRoom(room, roomId: 'room1');
      addTearDown(cubit.close);
    });

    void verifyNothingStarted() {
      verifyNever(
        () => repo.subscribe(
          roomId: any(named: 'roomId'),
          speakerId: any(named: 'speakerId'),
          targetLanguage: any(named: 'targetLanguage'),
          mode: any(named: 'mode'),
        ),
      );
      verifyNever(
        () => repo.changeLanguage(
          roomId: any(named: 'roomId'),
          speakerId: any(named: 'speakerId'),
          targetLanguage: any(named: 'targetLanguage'),
          mode: any(named: 'mode'),
        ),
      );
    }

    test('nothing starts without it', () async {
      await consent.takeBack();
      cubit.subscribe(speakerId: 'sp1', targetLanguage: 'ar');
      expect(cubit.state.subscriptions, isEmpty);
      verifyNothingStarted();
    });

    for (final online in [true, false]) {
      test('taken back ${online ? 'online' : 'offline'} stops all of it, and '
          'nothing starts it again', () {
        fakeAsync((async) {
          cubit
            ..subscribe(speakerId: 'sp1', targetLanguage: 'ar')
            ..subscribe(speakerId: 'sp2', targetLanguage: 'ar');
          onSubscribed?.call('sp1', 'ar', 600);
          // A retry is waiting.
          onUnavailable?.call('sp1', 'language_undetected', true);
          clearInteractions(repo);
          if (!online) {
            when(
              () => repo.unsubscribe(
                roomId: any(named: 'roomId'),
                speakerId: any(named: 'speakerId'),
              ),
            ).thenReturn(const Left(SocketFailure()));
          }

          consent.takeBack();
          for (final id in ['sp1', 'sp2']) {
            verify(
              () => repo.unsubscribe(roomId: 'room1', speakerId: id),
            ).called(1);
          }
          expect(cubit.state.subscriptions, isEmpty);

          reconnectListener?.call();
          async.elapse(const Duration(seconds: 5));
          cubit.changeLanguage(speakerId: 'sp1', targetLanguage: 'en');
          verifyNothingStarted();
        });
      });
    }
  });

  test('knows when the own voice is translated in this call', () {
    final cubit = build();
    addTearDown(cubit.close);
    // The news can come before the call screen is open.
    translatedRooms.value = {'room1'};
    expect(cubit.isOwnVoiceTranslated.value, isFalse);
    cubit.attachRoom(room, roomId: 'room1');
    expect(cubit.isOwnVoiceTranslated.value, isTrue);
    translatedRooms.value = {'room2'};
    expect(cubit.isOwnVoiceTranslated.value, isFalse);
  });
}
