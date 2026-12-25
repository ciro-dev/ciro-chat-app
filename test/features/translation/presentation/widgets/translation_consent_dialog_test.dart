import 'package:ciro_chat_app/features/translation/presentation/widgets/translation_consent_dialog.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../family_allowance/presentation/ui_test_helpers.dart';
import '../../consent_stub.dart';

void main() {
  setUpAll(initUiTests);

  late FakeConsent consent;
  bool? answer;

  Future<void> ask(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    bool given = false,
  }) async {
    registerConsent(consent = FakeConsent(given: given));
    answer = null;
    await pumpUi(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () async => answer = await askTranslationConsent(context),
          child: const Text('open'),
        ),
      ),
      scaffold: true,
      locale: locale,
      textScale: 2,
      width: 320,
      height: 640,
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  for (final locale in kLocales) {
    group('$locale', () {
      String text(String key) => tr(locale, 'translation_consent.$key');

      Future<void> tap(WidgetTester tester, String key) async {
        await tester.ensureVisible(find.text(text(key)));
        await tester.pumpAndSettle();
        await tester.tap(find.text(text(key)));
        await tester.pumpAndSettle();
      }

      testWidgets('names Google and offers both answers alike', (tester) async {
        await ask(tester, locale: locale);
        expect(find.text(text('title')), findsOneWidget);
        expect(text('body'), contains('Google'));
        expect(find.text(text('body')), findsOneWidget);
        final buttons = find.byType(FilledButton);
        expect(buttons, findsNWidgets(2));
        expect(
          tester.getSize(buttons.first).width,
          tester.getSize(buttons.last).width,
        );
        expect(
          tester.widget<FilledButton>(buttons.first).style,
          tester.widget<FilledButton>(buttons.last).style,
        );
        expectHealthyScreen(tester, locale);
      });

      testWidgets('allow is remembered', (tester) async {
        await ask(tester, locale: locale);
        await tap(tester, 'allow');
        expect(answer, isTrue);
        expect(consent.given.value, isTrue);

        answer = null;
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(find.text(text('title')), findsNothing);
        expect(answer, isTrue);
      });

      testWidgets('a refusal is asked again', (tester) async {
        await ask(tester, locale: locale);
        await tap(tester, 'refuse');
        expect(answer, isFalse);
        expect(consent.given.value, isFalse);

        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expect(find.text(text('title')), findsOneWidget);
      });
    });
  }

  testWidgets('only an answer or going back closes the question', (
    tester,
  ) async {
    await ask(tester);
    await tester.tapAt(const Offset(2, 2));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(answer, isFalse);
    expect(consent.given.value, isFalse);
  });
}
