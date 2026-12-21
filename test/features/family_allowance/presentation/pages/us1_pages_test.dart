import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/core/theme/app_colors.dart';
import 'package:ciro_chat_app/core/services/biometric_gate_service.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/allowance_settings.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/child_summary.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/family_role.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/link_code.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/money.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/spending_category.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/repositories/allowance_repository.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/repositories/family_repository.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/bloc/child_settings_cubit.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/bloc/family_role_cubit.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/bloc/link_child_cubit.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/bloc/link_to_parent_cubit.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/pages/child/link_confirm_page.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/pages/parent/add_child_qr_page.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/pages/parent/child_settings_page.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/pages/wallet_entry_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../ui_test_helpers.dart';

class FakeLinkChild extends MockCubit<LinkChildState>
    implements LinkChildCubit {}

class FakeLinkToParent extends MockCubit<LinkToParentState>
    implements LinkToParentCubit {}

class FakeFamilyRole extends MockCubit<FamilyRoleState>
    implements FamilyRoleCubit {}

class MockFamilyRepository extends Mock implements FamilyRepository {}

class MockAllowanceRepository extends Mock implements AllowanceRepository {}

class MockBiometricGate extends Mock implements BiometricGateService {}

/// A raw backend message that must never reach the screen.
const kNasty =
    'SELECT * FROM ledger WHERE secret=1 -- stack: Foo.bar(baz.ts:42)';

void main() {
  setUpAll(() async {
    await initUiTests();
    registerFallbackValue(
      const AllowanceSettings(
        childId: 'c1',
        monthlyAmount: Money(0),
        payoutDay: 1,
        dailyLimit: Money(100),
        perPurchaseMax: Money(100),
        blockedCategories: [],
        purchaseNotifications: true,
      ),
    );
  });

  const child = FamilyMember(
    id: 'c1',
    name: 'Sara Al-Qahtani',
    phone: '+966501234567',
  );
  final code = LinkCode(
    code: 'abc123',
    qrPayload: 'cirochat://family/link?c=abc123',
    expiresAt: DateTime.utc(2026, 11, 18, 10, 10),
  );
  final linked = ChildListItem(
    childId: 'c1',
    name: 'Sara Al-Qahtani',
    rev: 1,
    balance: const Money(0),
    spentToday: const Money(0),
    cardStatus: CardStatus.active,
    hasPendingRequest: false,
  );

  // ───────────────────────── AddChildQrPage (parent) ─────────────────────────

  group('AddChildQrPage', () {
    LinkChildState showing({
      Duration remaining = const Duration(minutes: 9, seconds: 41),
    }) => LinkChildState(
      status: LinkChildStatus.showingCode,
      code: code,
      remaining: remaining,
    );

    final states = <String, LinkChildState>{
      'creating': const LinkChildState(),
      'showing the code': showing(),
      'claimed (confirm step)': LinkChildState(
        status: LinkChildStatus.claimed,
        code: code,
        child: child,
        remaining: const Duration(minutes: 7),
      ),
      'confirming': LinkChildState(
        status: LinkChildStatus.confirming,
        code: code,
        child: child,
        remaining: const Duration(minutes: 7),
      ),
      'linked': LinkChildState(
        status: LinkChildStatus.linked,
        linkedChild: linked,
      ),
      'expired': const LinkChildState(status: LinkChildStatus.expired),
      'failure': const LinkChildState(
        status: LinkChildStatus.failure,
        errorCode: 'RATE_LIMITED',
      ),
      'offline while confirming': LinkChildState(
        status: LinkChildStatus.failure,
        code: code,
        child: child,
        errorCode: 'OFFLINE',
        remaining: const Duration(minutes: 5),
      ),
    };

    for (final locale in kLocales) {
      for (final entry in states.entries) {
        testWidgets(
          '${entry.key} renders in ${locale.languageCode} at 2x text without overflow',
          (tester) async {
            await pumpUi(
              tester,
              const AddChildQrPage(),
              providers: [
                BlocProvider<LinkChildCubit>.value(
                  value: stub(FakeLinkChild(), entry.value),
                ),
              ],
              locale: locale,
              textScale: 2.0,
            );
            expectHealthyScreen(tester, locale);
          },
        );
      }
    }

    for (final locale in kLocales) {
      testWidgets(
        'shows the QR code and a mm:ss countdown, always left-to-right (${locale.languageCode})',
        (tester) async {
          await pumpUi(
            tester,
            const AddChildQrPage(),
            providers: [
              BlocProvider<LinkChildCubit>.value(
                value: stub(FakeLinkChild(), showing()),
              ),
            ],
            locale: locale,
          );
          expect(find.byType(QrImageView), findsOneWidget);
          // The big countdown is its own LTR island so "09:41" never reads as "41:09" in Arabic.
          final big = find.text('09:41');
          expect(big, findsOneWidget);
          expect(Directionality.of(tester.element(big)), TextDirection.ltr);
          // And the sentence below it carries the same time, localized.
          expect(
            find.text(
              tr(
                locale,
                'allowance.addChild.expiresIn',
                args: {'time': '09:41'},
              ),
            ),
            findsOneWidget,
          );
          expect(
            find.text(tr(locale, 'allowance.addChild.instructions')),
            findsOneWidget,
          );
        },
      );
    }

    testWidgets('the countdown turns red in the last minute', (tester) async {
      await pumpUi(
        tester,
        const AddChildQrPage(),
        providers: [
          BlocProvider<LinkChildCubit>.value(
            value: stub(
              FakeLinkChild(),
              showing(remaining: const Duration(seconds: 42)),
            ),
          ),
        ],
      );
      expect(
        tester.widget<Text>(find.text('00:42')).style!.color,
        AppColors.error,
      );
      // …and not before.
      await pumpUi(
        tester,
        const AddChildQrPage(),
        providers: [
          BlocProvider<LinkChildCubit>.value(
            value: stub(
              FakeLinkChild(),
              showing(remaining: const Duration(minutes: 3)),
            ),
          ),
        ],
      );
      expect(
        tester.widget<Text>(find.text('03:00')).style!.color,
        AppColors.textPrimary,
      );
    });

    for (final locale in kLocales) {
      testWidgets(
        'the confirm step shows the child’s name and phone, phone left-to-right (${locale.languageCode})',
        (tester) async {
          final cubit = stub(
            FakeLinkChild(),
            LinkChildState(
              status: LinkChildStatus.claimed,
              code: code,
              child: child,
              remaining: const Duration(minutes: 7, seconds: 5),
            ),
          );
          await pumpUi(
            tester,
            const AddChildQrPage(),
            providers: [BlocProvider<LinkChildCubit>.value(value: cubit)],
            locale: locale,
          );
          expect(find.text('Sara Al-Qahtani'), findsOneWidget);
          final phone = find.text('+966501234567');
          expect(phone, findsOneWidget);
          expect(Directionality.of(tester.element(phone)), TextDirection.ltr);
          expect(
            find.text(tr(locale, 'allowance.addChild.confirmTitle')),
            findsOneWidget,
          );
          expect(
            find.text(tr(locale, 'allowance.addChild.confirm')),
            findsOneWidget,
          );
          expect(find.text(tr(locale, 'allowance.cancel')), findsOneWidget);
          when(() => cubit.confirm()).thenAnswer((_) async {});
          await tester.tap(find.text(tr(locale, 'allowance.addChild.confirm')));
          verify(() => cubit.confirm()).called(1);
        },
      );
    }

    testWidgets('while confirming the button is disabled and shows a spinner', (
      tester,
    ) async {
      final cubit = stub(
        FakeLinkChild(),
        LinkChildState(
          status: LinkChildStatus.confirming,
          code: code,
          child: child,
          remaining: const Duration(minutes: 7),
        ),
      );
      await pumpUi(
        tester,
        const AddChildQrPage(),
        providers: [BlocProvider<LinkChildCubit>.value(value: cubit)],
      );
      final button = tester.widget<ElevatedButton>(find.byType(ElevatedButton));
      expect(button.onPressed, isNull);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    for (final locale in kLocales) {
      testWidgets('an expired code offers a new one (${locale.languageCode})', (
        tester,
      ) async {
        final cubit = stub(
          FakeLinkChild(),
          const LinkChildState(status: LinkChildStatus.expired),
        );
        when(() => cubit.newCode()).thenAnswer((_) async {});
        await pumpUi(
          tester,
          const AddChildQrPage(),
          providers: [BlocProvider<LinkChildCubit>.value(value: cubit)],
          locale: locale,
        );
        expect(
          find.text(tr(locale, 'allowance.addChild.expired')),
          findsOneWidget,
        );
        await tester.tap(find.text(tr(locale, 'allowance.addChild.newCode')));
        verify(() => cubit.newCode()).called(1);
      });
    }

    for (final locale in kLocales) {
      testWidgets(
        'a failed code request shows only localized text, never the backend message (${locale.languageCode})',
        (tester) async {
          final repository = MockFamilyRepository();
          when(
            () => repository.watchLinkClaims(),
          ).thenAnswer((_) => const Stream<LinkClaim>.empty());
          when(() => repository.createLinkCode()).thenAnswer(
            (_) async => const Left(
              ServerFailure(kNasty, code: 'SOMETHING_NEW', statusCode: 500),
            ),
          );
          final cubit = LinkChildCubit(repository);
          addTearDown(cubit.close);
          await pumpUi(
            tester,
            const AddChildQrPage(),
            providers: [BlocProvider<LinkChildCubit>.value(value: cubit)],
            locale: locale,
          );
          await tester.runAsync(cubit.start);
          await tester.pump();
          expectNoRawMessage(tester, kNasty);
          expectNoRawMessage(tester, 'SOMETHING_NEW');
          expect(find.text(errorText(locale, 'SOMETHING_NEW')), findsOneWidget);
          expect(
            errorText(locale, 'SOMETHING_NEW'),
            tr(locale, 'allowance.errors.generic'),
          );
        },
      );
    }

    testWidgets(
      'a known backend code gets its own localized message (parent already has 10 children)',
      (tester) async {
        final cubit = stub(
          FakeLinkChild(),
          const LinkChildState(
            status: LinkChildStatus.failure,
            errorCode: 'MAX_CHILDREN_REACHED',
          ),
        );
        await pumpUi(
          tester,
          const AddChildQrPage(),
          providers: [BlocProvider<LinkChildCubit>.value(value: cubit)],
        );
        expect(
          find.text(
            tr(const Locale('en'), 'allowance.errors.MAX_CHILDREN_REACHED'),
          ),
          findsOneWidget,
        );
      },
    );
  });

  // ───────────────────────── ChildSettingsPage (parent) ─────────────────────────

  group('ChildSettingsPage', () {
    final base = AllowanceSettings(
      childId: 'c1',
      monthlyAmount: const Money(30000),
      payoutDay: 15,
      dailyLimit: const Money(5000),
      perPurchaseMax: const Money(3000),
      blockedCategories: const [SpendingCategory.gaming],
      alwaysBlockedCategories: SpendingCategory.alwaysBlocked,
      purchaseNotifications: true,
      nextPayoutDate: '2026-12-15',
    );

    late MockAllowanceRepository repository;
    late MockBiometricGate gate;

    setUp(() {
      repository = MockAllowanceRepository();
      gate = MockBiometricGate();
      when(
        () => repository.watchSettings('c1'),
      ).thenAnswer((_) => Stream.value(base));
      when(
        () => repository.refreshChildSettings('c1'),
      ).thenAnswer((_) async => Right(base));
      when(
        () => gate.confirm(any()),
      ).thenAnswer((_) async => BiometricResult.cancelled);
    });

    Future<ChildSettingsCubit> pumpReal(
      WidgetTester tester, {
      Locale locale = const Locale('en'),
      double scale = 1.0,
    }) async {
      final cubit = ChildSettingsCubit(repository, gate);
      addTearDown(cubit.close);
      cubit.load('c1');
      await pumpUi(
        tester,
        const ChildSettingsPage(),
        providers: [BlocProvider<ChildSettingsCubit>.value(value: cubit)],
        locale: locale,
        textScale: scale,
      );
      await tester.pump(const Duration(milliseconds: 100));
      return cubit;
    }

    for (final locale in kLocales) {
      testWidgets(
        'renders every control in ${locale.languageCode} at 2x text without overflow',
        (tester) async {
          await pumpReal(tester, locale: locale, scale: 2.0);
          expectHealthyScreen(tester, locale);
          expect(
            find.text(tr(locale, 'allowance.settings.monthlyAmount')),
            findsOneWidget,
          );
          expect(
            find.text(tr(locale, 'allowance.settings.dailyLimit')),
            findsOneWidget,
          );
          expect(
            find.text(tr(locale, 'allowance.settings.perPurchaseMax')),
            findsOneWidget,
          );
          expect(
            find.text(tr(locale, 'allowance.settings.save')),
            findsOneWidget,
          );
          expect(find.byType(TextFormField), findsNWidgets(3));
          // Every blockable category is offered; the three always-blocked ones are shown locked.
          expect(
            find.byType(FilterChip),
            findsNWidgets(SpendingCategory.blockable.length),
          );
          expect(find.byIcon(Icons.lock_outline), findsNWidgets(3));
          // The lower part of the list is built lazily: scroll to it and check that too.
          await tester.scrollUntilVisible(
            find.byType(SwitchListTile),
            300,
            scrollable: find.byType(Scrollable).first,
          );
          expect(find.byType(SwitchListTile), findsOneWidget);
          expect(
            find.text(tr(locale, 'allowance.settings.purchaseNotifications')),
            findsOneWidget,
          );
          expectNoOverflow(tester);
        },
      );
    }

    testWidgets('the form shows the saved values with two decimals', (
      tester,
    ) async {
      await pumpReal(tester);
      final fields = tester
          .widgetList<TextFormField>(find.byType(TextFormField))
          .map((f) => f.controller!.text)
          .toList();
      expect(fields, ['300.00', '50.00', '30.00']);
    });

    for (final locale in kLocales) {
      testWidgets(
        'US1-6: a per-purchase maximum above the daily limit shows the localized error and saves nothing (${locale.languageCode})',
        (tester) async {
          await pumpReal(tester, locale: locale);
          final fields = find.byType(TextFormField);
          await tester.enterText(fields.at(1), '20'); // daily
          await tester.enterText(fields.at(2), '25'); // per purchase, above it
          await tester.tap(find.text(tr(locale, 'allowance.settings.save')));
          await tester.pump();
          expect(
            find.text(
              tr(locale, 'allowance.errors.PER_PURCHASE_ABOVE_DAILY_LIMIT'),
            ),
            findsOneWidget,
          );
          verifyNever(() => gate.confirm(any()));
          verifyNever(() => repository.updateSettings(any()));
          expectNoRawKeys(tester);
        },
      );

      testWidgets(
        'an amount with more than 2 decimals is refused with localized text (${locale.languageCode})',
        (tester) async {
          await pumpReal(tester, locale: locale);
          await tester.enterText(find.byType(TextFormField).at(1), '10.999');
          await tester.tap(find.text(tr(locale, 'allowance.settings.save')));
          await tester.pump();
          expect(
            find.text(tr(locale, 'allowance.amount.invalid')),
            findsOneWidget,
          );
          verifyNever(() => gate.confirm(any()));
        },
      );

      testWidgets(
        'a zero daily limit is refused with localized text (${locale.languageCode})',
        (tester) async {
          await pumpReal(tester, locale: locale);
          await tester.enterText(find.byType(TextFormField).at(1), '0');
          await tester.tap(find.text(tr(locale, 'allowance.settings.save')));
          await tester.pump();
          expect(
            find.text(tr(locale, 'allowance.settings.mustBePositive')),
            findsOneWidget,
          );
        },
      );
    }

    testWidgets(
      'a zero monthly allowance is allowed (it turns the allowance off)',
      (tester) async {
        await pumpReal(tester);
        await tester.enterText(find.byType(TextFormField).at(0), '0');
        await tester.tap(
          find.text(tr(const Locale('en'), 'allowance.settings.save')),
        );
        await tester.pump();
        verify(() => gate.confirm(any())).called(1);
      },
    );

    testWidgets(
      'amounts typed with Arabic-Indic digits are accepted (an Arabic keyboard may produce them)',
      (tester) async {
        await pumpReal(tester, locale: const Locale('ar'));
        final fields = find.byType(TextFormField);
        await tester.enterText(fields.at(1), '٥٠٫٥٠');
        await tester.enterText(fields.at(2), '٣٠');
        await tester.tap(
          find.text(tr(const Locale('ar'), 'allowance.settings.save')),
        );
        await tester.pump();
        expect(
          find.text(tr(const Locale('ar'), 'allowance.amount.invalid')),
          findsNothing,
        );
        verify(() => gate.confirm(any())).called(1);
      },
    );

    testWidgets(
      'saving asks for the device unlock first, and a cancelled unlock sends nothing',
      (tester) async {
        await pumpReal(tester);
        await tester.tap(
          find.text(tr(const Locale('en'), 'allowance.settings.save')),
        );
        await tester.pump();
        verify(() => gate.confirm(any())).called(1);
        verifyNever(() => repository.updateSettings(any()));
      },
    );

    testWidgets(
      'the payout-day note explains that days past the month’s end pay on its last day',
      (tester) async {
        await pumpReal(tester);
        expect(
          find.textContaining(
            tr(
              const Locale('en'),
              'allowance.settings.payoutDayNote',
            ).substring(0, 20),
          ),
          findsOneWidget,
        );
      },
    );

    for (final locale in kLocales) {
      testWidgets(
        'a load failure shows only localized text and a retry, never the backend message (${locale.languageCode})',
        (tester) async {
          when(
            () => repository.watchSettings('c1'),
          ).thenAnswer((_) => const Stream<AllowanceSettings?>.empty());
          when(() => repository.refreshChildSettings('c1')).thenAnswer(
            (_) async => const Left(
              ServerFailure(kNasty, code: 'WEIRD_CODE', statusCode: 500),
            ),
          );
          await pumpReal(tester, locale: locale);
          await tester.pump();
          expectNoRawMessage(tester, kNasty);
          expectNoRawMessage(tester, 'WEIRD_CODE');
          expect(
            find.text(tr(locale, 'allowance.errors.generic')),
            findsOneWidget,
          );
          expect(find.text(tr(locale, 'allowance.retry')), findsOneWidget);
        },
      );

      testWidgets(
        'a failed save shows only localized text, never the backend message (${locale.languageCode})',
        (tester) async {
          when(
            () => gate.confirm(any()),
          ).thenAnswer((_) async => BiometricResult.passed);
          when(() => repository.updateSettings(any())).thenAnswer(
            (_) async => const Left(
              ServerFailure(kNasty, code: 'WEIRD_CODE', statusCode: 500),
            ),
          );
          await pumpReal(tester, locale: locale);
          await tester.tap(find.text(tr(locale, 'allowance.settings.save')));
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 300));
          expectNoRawMessage(tester, kNasty);
          expectNoRawMessage(tester, 'WEIRD_CODE');
          expect(
            find.text(tr(locale, 'allowance.errors.generic')),
            findsOneWidget,
          );
        },
      );
    }

    testWidgets('a device with no screen lock gets a localized explanation', (
      tester,
    ) async {
      when(
        () => gate.confirm(any()),
      ).thenAnswer((_) async => BiometricResult.unavailable);
      await pumpReal(tester);
      await tester.tap(
        find.text(tr(const Locale('en'), 'allowance.settings.save')),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(
        find.text(
          tr(const Locale('en'), 'allowance.errors.BIOMETRIC_UNAVAILABLE'),
        ),
        findsOneWidget,
      );
    });

    testWidgets(
      'a long Arabic payout date and blocked category chips wrap instead of overflowing',
      (tester) async {
        await pumpReal(tester, locale: const Locale('ar'), scale: 2.0);
        await tester.drag(find.byType(ListView), const Offset(0, -600));
        await tester.pump();
        expectNoOverflow(tester);
      },
    );
  });

  // ───────────────────────── LinkConfirmPage (child) ─────────────────────────

  group('LinkConfirmPage', () {
    final preview = LinkPreview(
      parentName: 'Mama Noura Al-Otaibi',
      expiresAt: DateTime.utc(2026, 11, 18, 10, 10),
    );
    final states = <String, LinkToParentState>{
      'previewing': const LinkToParentState(
        status: LinkToParentStatus.previewing,
        code: 'abc',
      ),
      'preview': LinkToParentState(
        status: LinkToParentStatus.preview,
        code: 'abc',
        preview: preview,
      ),
      'claiming': LinkToParentState(
        status: LinkToParentStatus.claiming,
        code: 'abc',
        preview: preview,
      ),
      'waiting for the parent': LinkToParentState(
        status: LinkToParentStatus.waiting,
        code: 'abc',
        preview: preview,
      ),
      'linked': LinkToParentState(
        status: LinkToParentStatus.linked,
        code: 'abc',
        preview: preview,
      ),
      'invalid QR': const LinkToParentState(
        status: LinkToParentStatus.invalidQr,
      ),
      'link code already used': const LinkToParentState(
        status: LinkToParentStatus.failure,
        code: 'abc',
        errorCode: 'LINK_CODE_ALREADY_USED',
      ),
      'offline': const LinkToParentState(
        status: LinkToParentStatus.failure,
        code: 'abc',
        errorCode: 'OFFLINE',
      ),
    };

    for (final locale in kLocales) {
      for (final entry in states.entries) {
        testWidgets(
          '${entry.key} renders in ${locale.languageCode} at 2x text without overflow',
          (tester) async {
            await pumpUi(
              tester,
              const LinkConfirmPage(),
              providers: [
                BlocProvider<LinkToParentCubit>.value(
                  value: stub(FakeLinkToParent(), entry.value),
                ),
              ],
              locale: locale,
              textScale: 2.0,
              scaffold: true,
            );
            expectHealthyScreen(tester, locale);
          },
        );
      }
    }

    for (final locale in kLocales) {
      testWidgets(
        'the preview names the parent and asks to confirm (${locale.languageCode})',
        (tester) async {
          final cubit = stub(
            FakeLinkToParent(),
            LinkToParentState(
              status: LinkToParentStatus.preview,
              code: 'abc',
              preview: preview,
            ),
          );
          when(() => cubit.confirm()).thenAnswer((_) async {});
          when(() => cubit.scanAgain()).thenReturn(null);
          await pumpUi(
            tester,
            const LinkConfirmPage(),
            providers: [BlocProvider<LinkToParentCubit>.value(value: cubit)],
            locale: locale,
            scaffold: true,
          );
          expect(
            find.text(
              tr(
                locale,
                'allowance.link.confirmTitle',
                args: {'name': 'Mama Noura Al-Otaibi'},
              ),
            ),
            findsOneWidget,
          );
          await tester.tap(find.text(tr(locale, 'allowance.link.confirm')));
          verify(() => cubit.confirm()).called(1);
          await tester.tap(find.text(tr(locale, 'allowance.cancel')));
          verify(() => cubit.scanAgain()).called(1);
        },
      );

      testWidgets(
        'each refusal has its own localized message (${locale.languageCode})',
        (tester) async {
          for (final code in [
            'LINK_CODE_ALREADY_USED',
            'LINK_CODE_INVALID_OR_EXPIRED',
            'CANNOT_LINK_SELF',
            'CHILD_ALREADY_LINKED',
            'ACCOUNT_IS_PARENT',
          ]) {
            final cubit = stub(
              FakeLinkToParent(),
              LinkToParentState(
                status: LinkToParentStatus.failure,
                code: 'abc',
                errorCode: code,
              ),
            );
            await pumpUi(
              tester,
              const LinkConfirmPage(),
              providers: [BlocProvider<LinkToParentCubit>.value(value: cubit)],
              locale: locale,
              scaffold: true,
            );
            expect(
              find.text(tr(locale, 'allowance.errors.$code')),
              findsOneWidget,
              reason: code,
            );
          }
        },
      );

      testWidgets(
        'a failed preview shows only localized text, never the backend message (${locale.languageCode})',
        (tester) async {
          final repository = MockFamilyRepository();
          when(
            () => repository.watchFamilyState(),
          ).thenAnswer((_) => const Stream<FamilyState>.empty());
          when(() => repository.previewLinkCode('abc123')).thenAnswer(
            (_) async => const Left(
              ServerFailure(kNasty, code: 'NEW_BACKEND_CODE', statusCode: 500),
            ),
          );
          final cubit = LinkToParentCubit(repository);
          addTearDown(cubit.close);
          await pumpUi(
            tester,
            const LinkConfirmPage(),
            providers: [BlocProvider<LinkToParentCubit>.value(value: cubit)],
            locale: locale,
            scaffold: true,
          );
          await tester.runAsync(
            () => cubit.onScanned('cirochat://family/link?c=abc123'),
          );
          await tester.pump();
          expectNoRawMessage(tester, kNasty);
          expectNoRawMessage(tester, 'NEW_BACKEND_CODE');
          expect(
            find.text(tr(locale, 'allowance.errors.generic')),
            findsOneWidget,
          );
          expect(
            find.text(tr(locale, 'allowance.link.scanAgain')),
            findsOneWidget,
          );
        },
      );
    }
  });

  // ───────────────────────── WalletEntryPage ─────────────────────────

  group('WalletEntryPage (FR-076)', () {
    Future<FakeFamilyRole> pumpEntry(
      WidgetTester tester,
      FamilyRoleState state, {
      Locale locale = const Locale('en'),
    }) async {
      final cubit = stub(FakeFamilyRole(), state);
      when(() => cubit.start()).thenReturn(null);
      when(() => cubit.refresh()).thenAnswer((_) async {});
      await pumpUi(
        tester,
        WalletEntryPage(
          childHomeBuilder: (_) => const Scaffold(body: Text('CHILD HOME')),
          walletBuilder: (_) => const Scaffold(body: Text('WALLET HOME')),
        ),
        providers: [BlocProvider<FamilyRoleCubit>.value(value: cubit)],
        locale: locale,
        textScale: 2.0,
      );
      return cubit;
    }

    for (final locale in kLocales) {
      testWidgets(
        'a linked child gets the allowance home (${locale.languageCode})',
        (tester) async {
          await pumpEntry(
            tester,
            const FamilyRoleState(role: FamilyRole.child, loaded: true),
            locale: locale,
          );
          expect(find.text('CHILD HOME'), findsOneWidget);
          expect(find.text('WALLET HOME'), findsNothing);
          expectNoOverflow(tester);
          expectDirection(tester, locale);
        },
      );
    }

    testWidgets('a parent and a user with no family get the wallet', (
      tester,
    ) async {
      await pumpEntry(
        tester,
        const FamilyRoleState(role: FamilyRole.parent, loaded: true),
      );
      expect(find.text('WALLET HOME'), findsOneWidget);
      await pumpEntry(
        tester,
        const FamilyRoleState(role: FamilyRole.none, loaded: true),
      );
      expect(find.text('WALLET HOME'), findsOneWidget);
      expect(find.text('CHILD HOME'), findsNothing);
    });

    testWidgets(
      'before the cached role is known it shows a spinner, not the wrong wallet',
      (tester) async {
        await pumpEntry(tester, const FamilyRoleState());
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
        expect(find.text('CHILD HOME'), findsNothing);
        expect(find.text('WALLET HOME'), findsNothing);
      },
    );

    testWidgets(
      'it starts the role cubit once and refreshes when the app resumes',
      (tester) async {
        final cubit = await pumpEntry(
          tester,
          const FamilyRoleState(role: FamilyRole.child, loaded: true),
        );
        verify(() => cubit.start()).called(1);
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        verify(() => cubit.refresh()).called(1);
      },
    );
  });
}
