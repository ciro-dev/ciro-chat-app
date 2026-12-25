import 'dart:async';
import 'dart:typed_data';

import 'package:ciro_chat_app/features/talk_translate/domain/entities/talk_event.dart';
import 'package:ciro_chat_app/features/talk_translate/domain/entities/talk_side.dart';
import 'package:ciro_chat_app/features/talk_translate/presentation/bloc/talk_translate_cubit.dart';
import 'package:ciro_chat_app/features/video_call/presentation/bloc/call_cubit.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

import '../talk_harness.dart';

void main() {
  late TalkHarness talk;

  setUp(() => talk = TalkHarness());

  group('languages', () {
    test(
      "start with the app's language and the other person's last one",
      () async {
        talk.repository.otherLanguage = 'tr';
        await talk.cubit.open('ar');
        expect((talk.state.myLanguage, talk.state.otherLanguage), ('ar', 'tr'));
        await talk.settle();
        expect(talk.state.remainingSeconds, 3600);
      },
    );

    test('start with Arabic and English the first time', () async {
      await talk.cubit.open('ar');
      expect((talk.state.myLanguage, talk.state.otherLanguage), ('ar', 'en'));
      await talk.cubit.open('en');
      expect((talk.state.myLanguage, talk.state.otherLanguage), ('en', 'ar'));
    });

    test('swap when both sides would be the same', () async {
      await talk.cubit.open('ar');
      talk.cubit.pickLanguage(TalkSide.other, 'ar');
      expect((talk.state.myLanguage, talk.state.otherLanguage), ('en', 'ar'));
      talk.cubit.pickLanguage(TalkSide.me, 'ar');
      expect((talk.state.myLanguage, talk.state.otherLanguage), ('ar', 'en'));
    });

    test("only the other person's language is remembered", () async {
      await talk.cubit.open('ar');
      talk.cubit.pickLanguage(TalkSide.me, 'fr');
      expect(talk.repository.otherLanguage, isNull);
      talk.cubit.pickLanguage(TalkSide.other, 'de');
      expect(talk.repository.otherLanguage, 'de');
    });
  });

  group('one press', () {
    setUp(() => talk.cubit.open('ar'));

    test('sends the speech in chunks of 100 ms while it is held', () async {
      await talk.speak(TalkSide.me, bytes: 7000);
      expect(talk.repository.sent, ['start ar-SA>en']);
      expect(talk.repository.chunks.map((c) => c.length), [3200, 3200]);
      expect(talk.state.holding, TalkSide.me);
      expect(talk.state.recorded, const Duration(milliseconds: 200));
      expect(talk.state.levels, hasLength(2));

      await talk.letGo(TalkSide.me);
      // The last 600 bytes, filled up with silence, go before the stop.
      expect(talk.repository.chunks.map((c) => c.length), [3200, 3200, 3200]);
      expect(talk.repository.sequence, [0, 1, 2]);
      expect(talk.repository.sent, ['start ar-SA>en', 'stop']);
      expect(talk.state.holding, isNull);
      expect(talk.state.translating, isTrue);
    });

    test('Egyptian speech on a phone from Egypt', () async {
      await talk.speak(TalkSide.me, region: 'EG');
      expect(talk.repository.sent, ['start ar-EG>en']);
    });

    test('the other person speaks the other way round', () async {
      await talk.speak(TalkSide.other);
      expect(talk.repository.sent, ['start en>ar']);
      await talk.letGo(TalkSide.other);
      talk.answer('It is near', 'إنها قريبة');
      final turn = talk.state.turns.single;
      expect(turn.side, TalkSide.other);
      expect((turn.sourceLanguage, turn.targetLanguage), ('en', 'ar'));
    });

    test('shows the text as it arrives', () async {
      await talk.speak(TalkSide.me);
      void text(String text, {bool translation = false, bool last = false}) =>
          talk.repository.reply(
            (id) =>
                TalkText(id, text, isTranslation: translation, isFinal: last),
          );

      text('Where');
      expect(talk.state.turns.single.source, 'Where');
      text('Where is it?', last: true);
      text('I am');
      text('I am late.', last: true);
      text('أين', translation: true);
      final turn = talk.state.turns.single;
      expect(turn.source, 'Where is it? I am late.');
      expect(turn.translation, 'أين');
    });

    test('is not heard before the button is let go', () async {
      await talk.speak(TalkSide.me);
      talk.repository.reply((id) => TalkAudio(id, Uint8List.fromList([1, 2])));
      await talk.settle();
      expect(talk.log, ['record']);
      expect(talk.state.turns.single.canReplay, isTrue);

      await talk.letGo(TalkSide.me);
      expect(talk.log, ['record', 'record off', 'play']);
      expect(talk.state.playing, talk.state.turns.single.id);
      // More of it comes while it plays.
      talk.repository.reply((id) => TalkAudio(id, Uint8List.fromList([3, 4])));
      await talk.settle();
      expect(talk.player.heard.single, [1, 2, 3, 4]);
    });

    test('ends with the new balance and can be heard again', () async {
      await talk.speak(TalkSide.me);
      await talk.letGo(TalkSide.me);
      talk.answer('أين المحطة؟', 'Where is the station?', left: 2940);
      expect(talk.state.canSpeak, isTrue);
      expect(talk.state.remainingSeconds, 2940);
      talk.player.finish();
      await talk.settle();
      expect(talk.state.playing, isNull);

      final turn = talk.state.turns.single.id;
      unawaited(talk.cubit.replay(turn));
      await talk.settle();
      expect(talk.player.heard, [
        [1, 2, 3, 4],
        [1, 2, 3, 4],
      ]);
      expect(talk.state.playing, turn);
      // A second tap stops it.
      await talk.cubit.replay(turn);
      expect(talk.state.playing, isNull);
    });

    test(
      'stops what is playing first, so the microphone never hears it',
      () async {
        await talk.speak(TalkSide.me);
        await talk.letGo(TalkSide.me);
        talk.answer('أهلا', 'Hello');
        talk.log.clear();
        await talk.speak(TalkSide.other);
        expect(talk.log, ['play off', 'record']);
        expect(talk.state.playing, isNull);
      },
    );

    test('the model is kept for test accounts', () async {
      await talk.speak(TalkSide.me);
      talk.repository
        ..reply((id) => TalkReady(id, model: 'gemini-live'))
        ..reply((id) => TalkText(id, 'Hi', isTranslation: true, isFinal: true));
      expect(talk.state.turns.single.model, 'gemini-live');
    });

    test('can take more than ten minutes', () async {
      await talk.speak(TalkSide.me, bytes: 11 * 60 * 10 * 3200);
      expect(talk.state.recorded, const Duration(minutes: 11));
      expect(talk.state.levels, hasLength(TalkTranslateState.levelCount));
      expect(talk.state.holding, TalkSide.me);
      expect(talk.repository.sequence.last, 6599);
    });

    test('ignores what belongs to another press', () async {
      await talk.speak(TalkSide.me);
      talk.repository.reply(
        (_) => const TalkText('old', 'x', isTranslation: true, isFinal: true),
      );
      expect(talk.state.turns, isEmpty);
    });
  });

  group('one button at a time', () {
    setUp(() => talk.cubit.open('ar'));

    test(
      'the second button does nothing, not even when it is let go',
      () async {
        await talk.speak(TalkSide.me);
        await talk.cubit.press(TalkSide.other);
        await talk.letGo(TalkSide.other);
        expect(talk.repository.sent, ['start ar-SA>en']);
        expect(talk.state.holding, TalkSide.me);
        expect(talk.recorder.isRecording, isTrue);
      },
    );

    test('and none while the translation is arriving', () async {
      await talk.speak(TalkSide.me);
      await talk.letGo(TalkSide.me);
      await talk.cubit.press(TalkSide.other);
      expect(talk.repository.sent, ['start ar-SA>en', 'stop']);
    });
  });

  group('a press that can not work', () {
    setUp(() => talk.cubit.open('ar'));

    test('a tap is not speech', () async {
      await talk.speak(TalkSide.me, bytes: 3200);
      await talk.letGo(TalkSide.me);
      expect(talk.repository.sent, ['start ar-SA>en', 'cancel']);
      expect(talk.notices, [TalkNotice.holdLonger]);
      expect(talk.state.canSpeak, isTrue);
    });

    test('let go before the microphone is on', () async {
      talk.recorder.slow = Completer();
      unawaited(talk.cubit.press(TalkSide.me));
      await talk.settle();
      await talk.letGo(TalkSide.me);
      talk.recorder.slow!.complete();
      await talk.settle();
      expect(talk.recorder.isRecording, isFalse);
      expect(talk.notices, [TalkNotice.holdLonger]);
      expect(talk.state.canSpeak, isTrue);
    });

    test('no connection', () async {
      talk.repository.connected.value = false;
      await talk.cubit.press(TalkSide.me);
      expect(talk.notices, [TalkNotice.offline]);
      expect(talk.log, isEmpty);
    });

    test(
      'the first press asks for the microphone, the second records',
      () async {
        talk.recorder.allowed = false;
        await talk.cubit.press(TalkSide.me);
        await talk.settle();
        expect(talk.log, ['ask']);
        expect(talk.repository.sent, isEmpty);
        expect(talk.notices, isEmpty);
        expect(talk.state.canSpeak, isTrue);

        await talk.speak(TalkSide.me);
        expect(talk.state.holding, TalkSide.me);
      },
    );

    test('says so when the microphone is refused', () async {
      talk.recorder
        ..allowed = false
        ..grants = false;
      await talk.cubit.press(TalkSide.me);
      await talk.settle();
      expect(talk.notices, [TalkNotice.microphoneRefused]);
      expect(talk.state.canSpeak, isTrue);
    });

    test('the microphone does not start', () async {
      talk.recorder.failure = Exception('in use');
      await talk.cubit.press(TalkSide.me);
      await talk.settle();
      expect(talk.notices, [TalkNotice.tryAgain]);
      expect(talk.repository.sent, ['start ar-SA>en', 'cancel']);
      expect(talk.state.canSpeak, isTrue);
    });
  });

  group('out of minutes', () {
    test('before a press', () async {
      talk.balance = 0;
      await talk.cubit.open('ar');
      await talk.settle();
      await talk.cubit.press(TalkSide.me);
      await talk.settle();
      expect(talk.notices, [TalkNotice.outOfMinutes]);
      expect(talk.log, isEmpty);
    });

    test('during a press: what was said stays and is heard', () async {
      await talk.cubit.open('ar');
      await talk.speak(TalkSide.me);
      talk.repository
        ..reply(
          (id) => TalkText(id, 'Hello', isTranslation: true, isFinal: true),
        )
        ..reply((id) => TalkAudio(id, Uint8List.fromList([1, 2])))
        ..reply((id) => TalkError(id, TalkErrorReason.insufficientCredits));
      await talk.settle();
      expect(talk.log, ['record', 'record off', 'play']);
      expect(talk.player.heard.single, [1, 2]);
      expect(talk.state.turns.single.translation, 'Hello');
      expect(talk.state.remainingSeconds, 0);
      expect(talk.state.holding, isNull);
      expect(talk.notices, [TalkNotice.outOfMinutes]);
      expect(talk.repository.sent, ['start ar-SA>en']);

      // The finger leaves the button only now.
      await talk.letGo(TalkSide.me);
      expect(talk.repository.sent, ['start ar-SA>en']);
    });

    test('after the button was let go', () async {
      await talk.cubit.open('ar');
      await talk.speak(TalkSide.me);
      await talk.letGo(TalkSide.me);
      talk.repository
        ..reply((id) => TalkAudio(id, Uint8List.fromList([1, 2])))
        ..reply((id) => TalkError(id, TalkErrorReason.insufficientCredits));
      await talk.settle();
      expect(talk.player.heard, [
        [1, 2],
      ]);
      expect(talk.state.playing, isNotNull);
      expect(talk.notices, [TalkNotice.outOfMinutes]);
    });
  });

  group('cancels and asks to try again', () {
    setUp(() async {
      await talk.cubit.open('ar');
      await talk.speak(TalkSide.me);
      talk.repository.reply(
        (id) => TalkText(id, 'half', isTranslation: false, isFinal: false),
      );
    });

    void expectCancelled() {
      expect(talk.repository.sent.last, 'cancel');
      expect(talk.recorder.isRecording, isFalse);
      expect(talk.state.turns, isEmpty);
      expect(talk.state.canSpeak, isTrue);
      expect(talk.notices, [TalkNotice.tryAgain]);
    }

    test('when the connection drops', () async {
      talk.repository.connected.value = false;
      await talk.settle();
      expectCancelled();
    });

    test('when a phone call takes the microphone', () async {
      talk.recorder.interrupted.add(null);
      await talk.settle();
      expectCancelled();
    });

    test('when the app leaves the screen', () async {
      talk.cubit.interrupt();
      await talk.settle();
      expectCancelled();
    });

    test('also while the translation is still arriving', () async {
      await talk.letGo(TalkSide.me);
      talk.cubit.interrupt();
      await talk.settle();
      expectCancelled();
      expect(talk.log.last, 'play off');
    });

    test('and reads the balance again', () async {
      final reads = talk.balanceReads;
      talk.cubit.interrupt();
      await talk.settle();
      expect(talk.balanceReads, reads + 1);
    });
  });

  test('leaving the screen only stops a finished translation', () async {
    await talk.cubit.open('ar');
    await talk.speak(TalkSide.me);
    await talk.letGo(TalkSide.me);
    talk.answer('أهلا', 'Hello');
    talk.cubit.interrupt();
    await talk.settle();
    expect(talk.notices, isEmpty);
    expect(talk.state.turns, hasLength(1));
    expect(talk.state.playing, isNull);
  });

  test('says why when the server refuses', () async {
    await talk.cubit.open('ar');
    for (final (reason, notice) in [
      (TalkErrorReason.unsupportedLanguage, TalkNotice.unsupportedLanguage),
      (TalkErrorReason.serviceOutage, TalkNotice.serviceOutage),
      (TalkErrorReason.busy, TalkNotice.busy),
    ]) {
      await talk.speak(TalkSide.me);
      talk.repository.reply((id) => TalkError(id, reason));
      await talk.settle();
      expect(talk.notices.last, notice);
      expect(talk.state.canSpeak, isTrue);
      expect(talk.recorder.isRecording, isFalse);
    }
  });

  test('gives up when the server never finishes', () {
    fakeAsync((time) {
      final talk = TalkHarness();
      unawaited(talk.cubit.open('ar'));
      time.flushMicrotasks();
      unawaited(talk.cubit.press(TalkSide.me));
      time.flushMicrotasks();
      talk.recorder.speak(5 * 3200);
      // A long press alone never ends it.
      time.elapse(const Duration(minutes: 12));
      expect(talk.state.holding, TalkSide.me);

      unawaited(talk.cubit.release(TalkSide.me));
      time.elapse(const Duration(seconds: 19));
      talk.repository.reply(
        (id) => TalkText(id, 'half', isTranslation: true, isFinal: false),
      );
      time.elapse(const Duration(seconds: 19));
      expect(talk.state.translating, isTrue);
      time.elapse(const Duration(seconds: 2));
      expect(talk.state.translating, isFalse);
      expect(talk.notices, [TalkNotice.serviceOutage]);
      expect(talk.repository.sent.last, 'cancel');
    });
  });

  group('during a Ciro call', () {
    test('the buttons are off until it ends', () async {
      final talk = TalkHarness(call: kActiveCall);
      await talk.cubit.open('ar');
      expect(talk.state.inCall, isTrue);
      await talk.cubit.press(TalkSide.me);
      expect(talk.log, isEmpty);

      talk.call(const CallEnded(reason: 'ended'));
      expect(talk.state.inCall, isFalse);
      await talk.speak(TalkSide.me);
      expect(talk.state.holding, TalkSide.me);
    });

    test('a call that comes in cancels the press', () async {
      await talk.cubit.open('ar');
      await talk.speak(TalkSide.me);
      talk.call(kActiveCall);
      await talk.settle();
      expect(talk.recorder.isRecording, isFalse);
      expect(talk.repository.sent.last, 'cancel');
      expect(talk.notices, [TalkNotice.tryAgain]);
      expect(talk.state.inCall, isTrue);
    });
  });

  test('closing the screen ends everything', () async {
    await talk.cubit.open('ar');
    await talk.speak(TalkSide.me);
    await talk.cubit.close();
    expect(talk.repository.sent, ['start ar-SA>en', 'cancel']);
    expect(talk.log, ['record', 'record off', 'recorder gone', 'player gone']);
    // Late events and a dropped connection reach nobody.
    talk.repository
      ..reply((id) => TalkDone(id))
      ..connected.value = false;
    await talk.settle();
  });

  test('loudness goes from silence to shouting', () {
    Uint8List tone(int sample) {
      final data = ByteData(3200);
      for (var i = 0; i < 1600; i++) {
        data.setInt16(i * 2, i.isEven ? sample : -sample, Endian.little);
      }
      return data.buffer.asUint8List();
    }

    expect(loudness(Uint8List(3200)), 0);
    expect(loudness(tone(32767)), 1);
    expect(loudness(tone(1000)), inInclusiveRange(0.3, 0.7));
    expect(loudness(Uint8List(0)), 0);
  });

  group('consent (P8)', () {
    test('a press without it records and sends nothing', () async {
      final talk = TalkHarness(consent: false);
      addTearDown(talk.cubit.close);
      await talk.cubit.open('ar');
      unawaited(talk.cubit.press(TalkSide.me));
      await talk.settle();
      expect(talk.notices, [TalkNotice.consentNeeded]);
      expect(talk.log, isEmpty);
      expect(talk.repository.sent, isEmpty);
      expect(talk.state.holding, isNull);
    });

    test('taking it back stops a press, and the next one is refused', () async {
      await talk.cubit.open('ar');
      await talk.speak(TalkSide.me);
      await talk.consent.takeBack();
      await talk.settle();
      expect(talk.recorder.isRecording, isFalse);
      expect(talk.repository.sent.last, 'cancel');

      unawaited(talk.cubit.press(TalkSide.me));
      await talk.settle();
      expect(talk.notices.last, TalkNotice.consentNeeded);
      expect(talk.repository.sent.last, 'cancel');
    });
  });
}
