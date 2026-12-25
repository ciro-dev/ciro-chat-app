import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/core/routing/app_router.dart';
import 'package:ciro_chat_app/features/translation/domain/entities/translation_subscription.dart';
import 'package:ciro_chat_app/features/translation/presentation/bloc/translation_cubit.dart';
import 'package:ciro_chat_app/features/translation/presentation/bloc/translation_state.dart';
import 'package:ciro_chat_app/features/translation/presentation/widgets/translation_notice.dart';
import 'package:ciro_chat_app/features/translation/presentation/widgets/translation_toggle_sheet.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../family_allowance/presentation/ui_test_helpers.dart';
import '../../../payment/minutes_shop_stub.dart';
import '../../consent_stub.dart';

class _MockTranslationCubit extends MockCubit<TranslationState>
    implements TranslationCubit {}

const _speaker = 'sp1';

TranslationState _state(TranslationStatus? status, {int? seconds}) =>
    TranslationState(
      remainingSeconds: seconds,
      subscriptions: {
        if (status != null)
          _speaker: TranslationSubscription(
            speakerId: _speaker,
            targetLanguage: 'fr',
            status: status,
          ),
      },
    );

void main() {
  setUpAll(() async {
    await initUiTests();
    registerFallbackValue(TranslationMode.captions);
  });

  late _MockTranslationCubit cubit;
  late FakeConsent consent;

  setUp(() {
    registerMinutesShop();
    registerConsent(consent = FakeConsent());
    cubit = _MockTranslationCubit();
    when(() => cubit.refreshBalance()).thenAnswer((_) async {});
    when(
      () => cubit.resolveTargetLanguage(
        any(),
        deviceLanguageCode: any(named: 'deviceLanguageCode'),
        supportedLanguages: any(named: 'supportedLanguages'),
      ),
    ).thenAnswer(
      (i) =>
          cubit.state.subscriptions[_speaker]?.targetLanguage ??
          i.namedArguments[#deviceLanguageCode] as String,
    );
  });

  Future<void> open(
    WidgetTester tester,
    TranslationState state, {
    Locale locale = const Locale('en'),
    bool isGroupCall = false,
    double textScale = 1,
  }) async {
    stub<TranslationCubit, TranslationState>(cubit, state);
    await pumpUi(
      tester,
      Builder(
        builder: (context) => TextButton(
          onPressed: () => TranslationToggleSheet.show(
            context,
            cubit: cubit,
            speakerId: _speaker,
            isGroupCall: isGroupCall,
          ),
          child: const Text('open'),
        ),
      ),
      scaffold: true,
      locale: locale,
      textScale: textScale,
      extraRoutes: {
        AppRouterName.buyMinutes: (_) => const Text('buy minutes page'),
      },
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  Future<void> apply(WidgetTester tester) async {
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();
    expect(find.byType(TranslationToggleSheet), findsNothing);
  }

  for (final locale in kLocales) {
    group('$locale', () {
      testWidgets('shows the minutes left, fresh from the server', (
        tester,
      ) async {
        await open(
          tester,
          _state(null, seconds: 720),
          locale: locale,
          textScale: 2,
        );

        verify(() => cubit.refreshBalance()).called(1);
        final minutes = tr(
          locale,
          'translation_minutes.other',
          args: {'n': '12'},
        );
        expect(
          find.text(
            tr(locale, 'translation_minutes_left', args: {'minutes': minutes}),
          ),
          findsOneWidget,
        );
        expectNoOverflow(tester);
      });

      testWidgets('only a group call says each person is counted', (
        tester,
      ) async {
        final note = find.text(tr(locale, 'translation_group_each_counted'));
        await open(tester, _state(null), locale: locale);
        expect(note, findsNothing);
        await apply(tester);

        await open(tester, _state(null), locale: locale, isGroupCall: true);
        expect(note, findsOneWidget);
      });

      testWidgets('translates into the language of the app', (tester) async {
        await open(tester, _state(null), locale: locale);
        await tester.tap(find.byType(Switch));
        await tester.pumpAndSettle();
        await apply(tester);

        verify(
          () => cubit.subscribe(
            speakerId: _speaker,
            targetLanguage: locale.languageCode,
          ),
        ).called(1);
      });
    });
  }

  group('text or voice', () {
    for (final locale in kLocales) {
      testWidgets('a 1:1 call can have the translated voice ($locale)', (
        tester,
      ) async {
        await open(
          tester,
          _state(TranslationStatus.active),
          locale: locale,
          textScale: 2,
        );
        final note = find.text(tr(locale, 'translation_mode_voice_note'));
        expect(note, findsNothing);
        await tester.tap(find.text(tr(locale, 'translation_mode_voice')));
        await tester.pumpAndSettle();
        expect(note, findsOneWidget);
        expectNoOverflow(tester);

        await apply(tester);
        verify(
          () => cubit.changeLanguage(
            speakerId: _speaker,
            targetLanguage: 'fr',
            mode: TranslationMode.voice,
          ),
        ).called(1);
      });
    }

    testWidgets('a group call has text only', (tester) async {
      await open(tester, _state(TranslationStatus.active), isGroupCall: true);
      expect(find.byType(SegmentedButton<TranslationMode>), findsNothing);
    });

    testWidgets('the model shows only when the server names it', (
      tester,
    ) async {
      await open(tester, _state(TranslationStatus.active));
      expect(find.text('model-x'), findsNothing);
      await apply(tester);
      await open(
        tester,
        const TranslationState(
          subscriptions: {
            _speaker: TranslationSubscription(
              speakerId: _speaker,
              targetLanguage: 'fr',
              status: TranslationStatus.active,
              model: 'model-x',
            ),
          },
        ),
      );
      expect(find.text('model-x'), findsOneWidget);
    });
  });

  testWidgets('sells minutes only while there are packages', (tester) async {
    final link = find.text(tr(const Locale('en'), 'buy_minutes.link'));
    await open(tester, _state(null, seconds: 0));
    expect(link, findsNothing);
    await apply(tester);

    registerMinutesShop(kMinutesPackages);
    await open(tester, _state(null, seconds: 0));
    await tester.tap(link);
    await tester.pumpAndSettle();
    expect(find.text('buy minutes page'), findsOneWidget);
    expect(find.byType(TranslationToggleSheet), findsNothing);
  });

  testWidgets('the out of minutes message leads to the buy screen', (
    tester,
  ) async {
    registerMinutesShop(kMinutesPackages);
    late BuildContext context;
    await pumpUi(
      tester,
      Builder(
        builder: (c) {
          context = c;
          return const SizedBox();
        },
      ),
      scaffold: true,
      extraRoutes: {
        AppRouterName.buyMinutes: (_) => const Text('buy minutes page'),
      },
    );
    final link = find.text(tr(const Locale('en'), 'buy_minutes.link'));

    showTranslationNotice(context, TranslationInterrupted());
    await tester.pump(const Duration(seconds: 1));
    expect(link, findsNothing);

    showTranslationNotice(context, TranslationCreditsExhausted());
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await tester.tap(link);
    await tester.pumpAndSettle();
    expect(find.text('buy minutes page'), findsOneWidget);
  });

  testWidgets('a refused translation opens as off and can be tried again', (
    tester,
  ) async {
    await open(tester, _state(TranslationStatus.denied));
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);

    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await apply(tester);
    verify(
      () => cubit.subscribe(speakerId: _speaker, targetLanguage: 'fr'),
    ).called(1);
  });

  testWidgets('applying nothing new sends nothing', (tester) async {
    await open(tester, _state(TranslationStatus.active));
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    await apply(tester);

    verifyNever(
      () => cubit.subscribe(
        speakerId: any(named: 'speakerId'),
        targetLanguage: any(named: 'targetLanguage'),
        mode: any(named: 'mode'),
      ),
    );
    verifyNever(() => cubit.unsubscribe(any()));
  });

  testWidgets('switching off ends the translation', (tester) async {
    await open(tester, _state(TranslationStatus.active));
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    await apply(tester);
    verify(() => cubit.unsubscribe(_speaker)).called(1);
  });

  testWidgets('another language changes the running translation', (
    tester,
  ) async {
    await open(tester, _state(TranslationStatus.active));
    await tester.tap(find.byType(RadioListTile<String>).first);
    await tester.pumpAndSettle();
    await apply(tester);
    verify(
      () => cubit.changeLanguage(
        speakerId: _speaker,
        targetLanguage: any(named: 'targetLanguage', that: isNot('fr')),
      ),
    ).called(1);
  });

  group('translationMinutes', () {
    for (final locale in kLocales) {
      testWidgets('$locale', (tester) async {
        late BuildContext context;
        await pumpUi(
          tester,
          Builder(
            builder: (c) {
              context = c;
              return const SizedBox();
            },
          ),
          scaffold: true,
          locale: locale,
        );
        String form(String key, [int? n]) =>
            tr(locale, 'translation_minutes.$key', args: {'n': '$n'});
        expect(translationMinutes(59), form('less'));
        expect(translationMinutes(60), form('one', 1));
        expect(translationMinutes(120), form('two', 2));
        expect(translationMinutes(599), form('few', 9));
        expect(translationMinutes(660), form('other', 11));
        expect(translationMinutes(0), form('other', 0));

        for (final (event, text) in [
          (
            TranslationRefused('insufficient_credits'),
            'translation_denied_insufficient_credits',
          ),
          (
            TranslationRefused('voice_not_supported'),
            'translation_denied_voice_not_supported',
          ),
          (TranslationRefused('something_new'), 'translation_denied_unknown'),
          (TranslationInterrupted(), 'translation_unavailable_badge'),
          (TranslationCreditsExhausted(), 'translation_credits_exhausted'),
          (TranslationSocketError(_speaker), 'translation_no_connection'),
        ]) {
          showTranslationNotice(context, event);
          for (var i = 0; i < 10; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(find.text(tr(locale, text)), findsOneWidget, reason: text);
        }
      });
    }
  });

  group('without the consent', () {
    const locale = Locale('en');
    setUp(() => registerConsent(consent = FakeConsent(given: false)));

    Future<void> answer(WidgetTester tester, String key) async {
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();
      await tester.tap(find.text(tr(locale, 'translation_consent.$key')));
      await tester.pumpAndSettle();
    }

    testWidgets('a refusal starts nothing and is asked again', (tester) async {
      await open(tester, _state(null));
      await answer(tester, 'refuse');
      expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
      await answer(tester, 'refuse');
      await apply(tester);
      verifyNever(
        () => cubit.subscribe(
          speakerId: any(named: 'speakerId'),
          targetLanguage: any(named: 'targetLanguage'),
          mode: any(named: 'mode'),
        ),
      );
    });

    testWidgets('allow turns the switch on', (tester) async {
      await open(tester, _state(null));
      await answer(tester, 'allow');
      expect(consent.given.value, isTrue);
      expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
      await apply(tester);
      verify(
        () => cubit.subscribe(speakerId: _speaker, targetLanguage: 'en'),
      ).called(1);
    });
  });
}
