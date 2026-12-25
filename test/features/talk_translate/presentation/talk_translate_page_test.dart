import 'dart:typed_data';

import 'package:ciro_chat_app/core/routing/app_router.dart';
import 'package:ciro_chat_app/features/payment/domain/entities/minutes_package.dart';
import 'package:ciro_chat_app/features/payment/presentation/widgets/buy_minutes_link.dart';
import 'package:ciro_chat_app/features/talk_translate/domain/entities/talk_event.dart';
import 'package:ciro_chat_app/features/talk_translate/domain/entities/talk_side.dart';
import 'package:ciro_chat_app/features/talk_translate/presentation/bloc/talk_translate_cubit.dart';
import 'package:ciro_chat_app/features/talk_translate/presentation/pages/talk_translate_page.dart';
import 'package:ciro_chat_app/features/talk_translate/presentation/widgets/talk_bubble.dart';
import 'package:ciro_chat_app/features/video_call/presentation/bloc/call_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

import '../../family_allowance/presentation/ui_test_helpers.dart';
import '../../payment/minutes_shop_stub.dart';
import '../../translation/consent_stub.dart';
import '../talk_harness.dart';

void main() {
  setUpAll(initUiTests);

  Future<TalkHarness> open(
    WidgetTester tester, {
    Locale locale = const Locale('ar'),
    int balance = 3600,
    CallState call = const CallIdle(),
    List<MinutesPackage> forSale = kMinutesPackages,
    double textScale = 1,
    double width = 360,
    double height = 800,
    String? otherLanguage,
    Map<String, WidgetBuilder> extraRoutes = const {},
    bool consent = true,
  }) async {
    registerMinutesShop(forSale);
    final talk = TalkHarness(balance: balance, call: call, consent: consent);
    registerConsent(talk.consent);
    talk.repository.otherLanguage = otherLanguage;
    addTearDown(talk.cubit.close);
    await pumpUi(
      tester,
      const TalkTranslatePage(),
      providers: [BlocProvider<TalkTranslateCubit>.value(value: talk.cubit)],
      locale: locale,
      textScale: textScale,
      width: width,
      height: height,
      extraRoutes: extraRoutes,
    );
    await tester.pump();
    return talk;
  }

  final microphones = find.byIcon(Icons.mic_none_rounded);

  /// Puts a finger on the first (me) or the last (other) button.
  Future<TestGesture> hold(
    WidgetTester tester,
    TalkHarness talk, {
    TalkSide side = TalkSide.me,
  }) async {
    final finger = await tester.startGesture(
      tester.getCenter(
        side == TalkSide.me ? microphones.first : microphones.last,
      ),
      pointer: side.index + 1,
    );
    await tester.pump();
    await tester.pump();
    return finger;
  }

  Future<void> pumpSome(WidgetTester tester) async {
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  for (final locale in kLocales) {
    group('in ${locale.languageCode}', () {
      String text(String key) => tr(locale, 'talk_translate.$key');

      testWidgets('starts with an explanation and two buttons', (tester) async {
        await open(tester, locale: locale);
        expect(find.text(text('start_title')), findsOneWidget);
        expect(find.text(text('start_body')), findsOneWidget);
        expect(find.text(tr(locale, 'language_names.en')), findsOneWidget);
        expect(find.text(tr(locale, 'language_names.ar')), findsOneWidget);
        // The other person reads their button in their own language.
        expect(find.text('Hold and speak'), findsOneWidget);
        expect(find.text('اضغط مطولًا وتحدث'), findsOneWidget);
        expect(
          find.text(tr(locale, 'translation_minutes.other', args: {'n': '60'})),
          findsOneWidget,
        );
        expectNoRawKeys(tester);
        expectDirection(tester, locale);
        expectNoOverflow(tester);
      });

      testWidgets('fits a small phone with large text', (tester) async {
        final talk = await open(
          tester,
          locale: locale,
          textScale: 2,
          width: 320,
          height: 640,
          otherLanguage: 'de',
        );
        expectNoOverflow(tester);
        final finger = await hold(tester, talk);
        talk.recorder.speak(20 * 3200);
        talk.answer('أين أقرب محطة وقود؟', 'Wo ist die nächste Tankstelle?');
        await pumpSome(tester);
        expectNoOverflow(tester);
        await finger.up();
        await pumpSome(tester);
        expectNoOverflow(tester);
      });
    });
  }

  testWidgets('holding records, letting go plays the translation', (
    tester,
  ) async {
    final talk = await open(tester);
    final finger = await hold(tester, talk);
    expect(talk.state.holding, TalkSide.me);
    talk.recorder.speak(32 * 3200);
    talk.repository.reply(
      (id) => TalkText(
        id,
        'Where is the nearest',
        isTranslation: true,
        isFinal: false,
      ),
    );
    await tester.pump();
    expect(find.text('0:03'), findsOneWidget);
    expect(find.text('ارفع إصبعك لتسمع الترجمة'), findsOneWidget);
    expect(find.text('Where is the nearest'), findsOneWidget);
    // The languages can't change while someone speaks.
    expect(find.text('الإنجليزية'), findsNothing);

    await finger.up();
    await tester.pump();
    await tester.pump();
    expect(find.text('جارٍ الترجمة…'), findsOneWidget);
    expect(talk.repository.sent.last, 'stop');

    talk.answer('أين أقرب محطة وقود؟', 'Where is the nearest petrol station?');
    await tester.pump();
    expect(find.text('أين أقرب محطة وقود؟'), findsOneWidget);
    expect(find.text('Hold and speak'), findsOneWidget);
    expect(find.byIcon(Icons.stop_rounded), findsOneWidget);
    talk.player.finish();
    await tester.pump();
    await tester.pump();

    await tester.tap(find.byTooltip('استمع مرة أخرى'));
    await tester.pump();
    expect(talk.player.heard, hasLength(2));
  });

  testWidgets('the button stays under the finger while it is held', (
    tester,
  ) async {
    final talk = await open(tester);
    final before = tester.getCenter(microphones.first);
    final finger = await hold(tester, talk);
    await pumpSome(tester);
    expect(tester.getCenter(microphones.first), before);
    await finger.up();
    await pumpSome(tester);
  });

  testWidgets('only the first of two held buttons records', (tester) async {
    final talk = await open(tester);
    final mine = await hold(tester, talk);
    final other = await hold(tester, talk, side: TalkSide.other);
    talk.recorder.speak(5 * 3200);
    await tester.pump();
    expect(talk.repository.sent, ['start ar-SA>en']);
    await other.up();
    await tester.pump();
    expect(talk.state.holding, TalkSide.me);
    await mine.up();
    await tester.pump();
    await tester.pump();
    expect(talk.repository.sent, ['start ar-SA>en', 'stop']);
    talk.cubit.interrupt();
    await pumpSome(tester);
  });

  testWidgets('a cancelled touch lets the button go', (tester) async {
    final talk = await open(tester);
    final finger = await hold(tester, talk);
    talk.recorder.speak(5 * 3200);
    await finger.cancel();
    await tester.pump();
    await tester.pump();
    expect(talk.repository.sent.last, 'stop');
    talk.cubit.interrupt();
    await pumpSome(tester);
  });

  testWidgets('each text has the direction of its language', (tester) async {
    final talk = await open(tester);
    final finger = await hold(tester, talk, side: TalkSide.other);
    expect(find.text('Release to hear the translation'), findsOneWidget);
    talk.recorder.speak(5 * 3200);
    await finger.up();
    await tester.pump();
    await tester.pump();
    talk.answer('It is on the right.', 'على اليمين.');
    await tester.pump();
    TextDirection? direction(String text) =>
        tester.widget<Text>(find.text(text)).textDirection;
    expect(direction('It is on the right.'), TextDirection.ltr);
    expect(direction('على اليمين.'), TextDirection.rtl);
    // The other person's bubble is on their side.
    final bubble = find.descendant(
      of: find.byType(TalkBubble),
      matching: find.byType(Container),
    );
    expect(tester.getTopLeft(bubble.first).dx, 20);
  });

  testWidgets('picks a language, in its own name too', (tester) async {
    final talk = await open(tester);
    await tester.tap(find.text('الإنجليزية'));
    await tester.pumpAndSettle();
    expect(find.text('لغة الشخص الآخر'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.text('Türkçe'),
      200,
      scrollable: find.byType(Scrollable).last,
    );
    await tester.ensureVisible(find.text('Türkçe'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Türkçe'));
    await tester.pumpAndSettle();
    expect(talk.state.otherLanguage, 'tr');
    expect(find.text('Basılı tutup konuşun'), findsOneWidget);
    expect(talk.repository.otherLanguage, 'tr');
  });

  testWidgets('out of minutes opens a way to buy and reads the balance after', (
    tester,
  ) async {
    BuyMinutesFrom? from;
    final talk = await open(
      tester,
      balance: 0,
      extraRoutes: {
        AppRouterName.buyMinutes: (context) {
          from = GoRouterState.of(context).extra as BuyMinutesFrom?;
          return TextButton(
            onPressed: () => context.pop(),
            child: const Text('bought'),
          );
        },
      },
    );
    final finger = await hold(tester, talk);
    await finger.up();
    await tester.pumpAndSettle();
    expect(find.text('انتهت دقائق الترجمة'), findsOneWidget);
    expect(talk.repository.sent, isEmpty);

    await tester.tap(find.text('شراء دقائق'));
    await tester.pumpAndSettle();
    expect(from, BuyMinutesFrom.talkTranslate);
    talk.balance = 10800;
    await tester.tap(find.text('bought'));
    await tester.pumpAndSettle();
    expect(find.text('180 دقيقة'), findsOneWidget);
  });

  testWidgets('offers nothing to buy while nothing is for sale', (
    tester,
  ) async {
    final talk = await open(tester, balance: 0, forSale: const []);
    final finger = await hold(tester, talk);
    await finger.up();
    await tester.pumpAndSettle();
    expect(find.text('انتهت دقائق الترجمة'), findsOneWidget);
    expect(find.text('شراء دقائق'), findsNothing);
    expect(
      find.text(tr(const Locale('ar'), 'talk_translate.out_body_no_shop')),
      findsOneWidget,
    );
    await tester.tap(find.text('ليس الآن'));
    await tester.pumpAndSettle();
    expect(find.text('انتهت دقائق الترجمة'), findsNothing);
  });

  testWidgets('says why a press ended', (tester) async {
    final talk = await open(tester);
    final finger = await hold(tester, talk);
    talk.recorder.interrupted.add(null);
    await pumpSome(tester);
    expect(
      find.text(tr(const Locale('ar'), 'talk_translate.try_again')),
      findsOneWidget,
    );
    await finger.up();
    await pumpSome(tester);
    expect(talk.repository.sent, ['start ar-SA>en', 'cancel']);
  });

  testWidgets('leaving the app cancels the press', (tester) async {
    final talk = await open(tester);
    final finger = await hold(tester, talk);
    addTearDown(
      () => tester.binding.handleAppLifecycleStateChanged(
        AppLifecycleState.resumed,
      ),
    );
    // A system question over the app is not leaving it.
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    expect(talk.state.holding, TalkSide.me);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await tester.pump();
    expect(talk.repository.sent.last, 'cancel');
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await finger.up();
    await pumpSome(tester);
  });

  testWidgets('has no buttons during a Ciro call', (tester) async {
    final talk = await open(tester, call: kActiveCall);
    expect(microphones, findsNothing);
    expect(
      find.text(tr(const Locale('ar'), 'talk_translate.in_call')),
      findsOneWidget,
    );
    talk.call(const CallIdle());
    await tester.pump();
    await tester.pump();
    expect(microphones, findsNWidgets(2));
  });

  testWidgets('a screen reader starts and stops with a tap', (tester) async {
    final handle = tester.ensureSemantics();
    final talk = await open(tester);
    tester.semantics.tap(find.semantics.byLabel('اضغط مطولًا وتحدث, العربية'));
    await tester.pump();
    await tester.pump();
    expect(talk.state.holding, TalkSide.me);
    talk.recorder.speak(5 * 3200);
    await tester.pump();
    tester.semantics.tap(
      find.semantics.byLabel('ارفع إصبعك لتسمع الترجمة, العربية'),
    );
    await tester.pump();
    await tester.pump();
    expect(talk.repository.sent.last, 'stop');
    talk.cubit.interrupt();
    await pumpSome(tester);
    handle.dispose();
  });

  testWidgets('shows the model to test accounts', (tester) async {
    final talk = await open(tester);
    final finger = await hold(tester, talk);
    talk.repository
      ..reply((id) => TalkReady(id, model: 'google-plus'))
      ..reply((id) => TalkAudio(id, Uint8List(2)));
    await tester.pump();
    expect(find.textContaining('google-plus'), findsOneWidget);
    await finger.up();
    talk.cubit.interrupt();
    await pumpSome(tester);
  });

  testWidgets('asks before the first translation, once for two fingers', (
    tester,
  ) async {
    const locale = Locale('ar');
    final talk = await open(tester, consent: false);
    Future<void> pressBoth() async {
      final fingers = [
        for (final (i, button) in [microphones.first, microphones.last].indexed)
          await tester.startGesture(tester.getCenter(button), pointer: i + 1),
      ];
      for (final finger in fingers) {
        await finger.up();
      }
      await pumpSome(tester);
      expect(
        find.text(tr(locale, 'translation_consent.title')),
        findsOneWidget,
      );
      expect(talk.repository.sent, isEmpty);
      expect(talk.log, isEmpty);
    }

    await pressBoth();
    await tester.tap(find.text(tr(locale, 'translation_consent.refuse')));
    await pumpSome(tester);
    // The next press asks again.
    await pressBoth();
    await tester.tap(find.text(tr(locale, 'translation_consent.allow')));
    await pumpSome(tester);
    expect(talk.repository.sent, isEmpty);

    final finger = await hold(tester, talk);
    expect(talk.repository.sent.single, startsWith('start'));
    await finger.up();
    talk.cubit.interrupt();
    await pumpSome(tester);
  });
}
