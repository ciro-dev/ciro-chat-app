import 'dart:collection';
import 'dart:io';

import 'package:ciro_chat_app/features/translation/presentation/widgets/translation_toggle_sheet.dart';
import 'package:ciro_chat_app/features/video_call/presentation/pages/video_call_screen.dart';
import 'package:ciro_chat_app/features/video_call/presentation/utils/room_people.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../family_allowance/presentation/ui_test_helpers.dart';
import 'call_screen_harness.dart';

/// Mobile task 5: the translated voice is a participant, but not a person.
void main() {
  const voice = 'translation-voice:test:ar';

  setUpAll(() async {
    await initUiTests();
    CallScreenHarness.registerFallbacks();
  });

  test('people leaves out the translated voice', () {
    final h = CallScreenHarness();
    final room = MockRoom();
    final all = {
      for (final id in [voice, 'omar', 'sara']) id: h.join(id),
    };
    when(() => room.remoteParticipants).thenReturn(UnmodifiableMapView(all));
    expect(room.people.map((p) => p.identity), ['omar', 'sara']);
  });

  test('the call screens read people, never all participants', () {
    final bad = [
      for (final f in Directory(
        'lib/features/video_call/presentation',
      ).listSync(recursive: true).whereType<File>())
        if (f.path.endsWith('.dart') &&
            !f.path.endsWith('room_people.dart') &&
            f.readAsStringSync().contains('.remoteParticipants'))
          f.path,
    ];
    expect(bad, isEmpty);
  });

  group('1:1 call', () {
    late CallScreenHarness h;
    setUp(() async {
      h = CallScreenHarness();
      await h.setUp();
    });
    tearDown(() => h.tearDown());

    testWidgets('ends when the other person leaves, though the voice stays', (
      tester,
    ) async {
      h
        ..join(voice)
        ..join('omar');
      await h.open(tester);
      h.notify();
      await h.settle(tester);
      expect(find.byType(VideoCallScreen), findsOneWidget);

      h
        ..leave('omar')
        ..notify();
      await h.settle(tester);
      expect(find.byType(VideoCallScreen), findsNothing);
      expect(find.text('chats'), findsOneWidget);
      verify(() => h.room.disconnect()).called(1);
    });

    testWidgets('stays open while only the voice comes and goes', (
      tester,
    ) async {
      h.join('omar');
      await h.open(tester);
      h.join(voice);
      h.notify();
      h.leave(voice);
      h.notify();
      await h.settle(tester);
      expect(find.byType(VideoCallScreen), findsOneWidget);
    });

    testWidgets('Translate is for the person, also when the voice is first', (
      tester,
    ) async {
      h
        ..join(voice)
        ..join('omar');
      await h.open(tester);
      await tester.tap(find.byIcon(Icons.menu));
      await h.settle(tester);
      await tester.tap(find.textContaining('Translate').first);
      await h.settle(tester);
      expect(
        tester
            .widget<TranslationToggleSheet>(find.byType(TranslationToggleSheet))
            .speakerId,
        'omar',
      );
    });
  });
}
