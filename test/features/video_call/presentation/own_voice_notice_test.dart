import 'package:ciro_chat_app/features/translation/presentation/widgets/own_voice_notice.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../family_allowance/presentation/ui_test_helpers.dart';
import 'call_screen_harness.dart';

/// Whoever is translated sees it, in both kinds of call.
void main() {
  setUpAll(() async {
    await initUiTests();
    CallScreenHarness.registerFallbacks();
  });

  late CallScreenHarness h;
  setUp(() async {
    h = CallScreenHarness();
    await h.setUp();
    h.join('omar');
  });
  tearDown(() => h.tearDown());

  for (final locale in kLocales) {
    for (final group in [false, true]) {
      testWidgets('$locale, ${group ? 'group' : '1:1'} call', (tester) async {
        final text = tr(locale, 'translation_consent.own_voice');
        expect(text, contains('Google'));
        final room = group ? 'group-1' : 'call_me_omar';

        await h.open(tester, locale: locale, textScale: 2, group: group);
        // Without the notice, a call screen already overflows at 2x text.
        while (tester.takeException() != null) {}
        expect(find.byType(OwnVoiceNotice), findsOneWidget);
        expect(find.text(text), findsNothing);

        h.translatedRooms.value = {'another call'};
        await tester.pump();
        expect(find.text(text), findsNothing);

        h.translatedRooms.value = {room};
        await tester.pump();
        expect(find.text(text), findsOneWidget);
        final box = tester.getRect(find.text(text));
        expect(box.left, greaterThanOrEqualTo(0));
        expect(box.right, lessThanOrEqualTo(390));

        h.translatedRooms.value = {};
        await tester.pump();
        expect(find.text(text), findsNothing);
      });
    }
  }

  testWidgets('a translation that began before the screen opened is shown', (
    tester,
  ) async {
    h.translatedRooms.value = {'call_me_omar'};
    await h.open(tester);
    expect(
      find.text(tr(const Locale('en'), 'translation_consent.own_voice')),
      findsOneWidget,
    );
  });

  testWidgets('nothing is sent for a call without the consent', (tester) async {
    await h.consent.takeBack();
    await h.open(tester);
    await tester.tap(find.byIcon(Icons.menu));
    await h.settle(tester);
    await tester.tap(find.textContaining('Translate').first);
    await h.settle(tester);
    await tester.tap(find.byType(Switch));
    await h.settle(tester);
    await tester.tap(
      find.text(tr(const Locale('en'), 'translation_consent.refuse')),
    );
    await h.settle(tester);
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    await tester.ensureVisible(find.byType(FilledButton));
    await tester.tap(find.byType(FilledButton));
    await h.settle(tester);
    verifyNever(
      () => h.translationRepository.subscribe(
        roomId: any(named: 'roomId'),
        speakerId: any(named: 'speakerId'),
        targetLanguage: any(named: 'targetLanguage'),
        mode: any(named: 'mode'),
      ),
    );
  });
}
