import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/core/theme/app_constants.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/child_summary.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/family_role.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/money.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/spending_category.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/repositories/allowance_repository.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/bloc/children_list_cubit.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/bloc/parent_wallet_cubit.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/widgets/amount_input.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/widgets/category_chips.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/widgets/child_tile.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/widgets/children_section.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/widgets/dev_tools_tap_target.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/widgets/money_action_sheet.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/widgets/parent_balance_card.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/widgets/pay_now_banner.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/widgets/qr_countdown.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../ui_test_helpers.dart';

class FakeChildrenList extends MockCubit<ChildrenListState>
    implements ChildrenListCubit {}

class MockAllowanceRepository extends Mock implements AllowanceRepository {}

const kNasty =
    'SELECT * FROM wallets WHERE owner=1 -- stack: Foo.bar(baz.ts:42)';

ChildListItem kid(
  String id,
  String name, {
  bool pending = false,
  CardStatus card = CardStatus.active,
  int balance = 17550,
  int spent = 2500,
}) => ChildListItem(
  childId: id,
  name: name,
  rev: 1,
  balance: Money(balance),
  spentToday: Money(spent),
  cardStatus: card,
  hasPendingRequest: pending,
);

void main() {
  setUpAll(initUiTests);

  // ───────────── the helpers themselves: they must catch what they claim to ─────────────

  group('test helpers catch real problems (so a clean run means something)', () {
    testWidgets('an overflowing row is reported', (tester) async {
      await pumpUi(
        tester,
        const Row(
          children: [
            Text(
              'a very very long label that cannot possibly fit on one line, no way',
            ),
            Text('another long label'),
          ],
        ),
        scaffold: true,
        textScale: 2.0,
      );
      expect(tester.takeException(), isNotNull);
    });

    testWidgets(
      'a direction-bearing icon that does not mirror is reported; a Material one passes',
      (tester) async {
        final fixed = IconData(
          Icons.chevron_right.codePoint,
          fontFamily: 'MaterialIcons',
        );
        await pumpUi(
          tester,
          Icon(fixed),
          scaffold: true,
          locale: const Locale('ar'),
        );
        expect(
          () => expectDirectionalIconsMirror(tester),
          throwsA(isA<TestFailure>()),
        );
        await pumpUi(
          tester,
          const Icon(Icons.chevron_right),
          scaffold: true,
          locale: const Locale('ar'),
        );
        expectDirectionalIconsMirror(tester);
      },
    );

    testWidgets('leaked backend text and untranslated keys are reported', (
      tester,
    ) async {
      await pumpUi(
        tester,
        const Column(
          children: [Text(kNasty), Text('allowance.some.missing.key')],
        ),
        scaffold: true,
      );
      expect(
        () => expectNoRawMessage(tester, kNasty),
        throwsA(isA<TestFailure>()),
      );
      expect(() => expectNoRawKeys(tester), throwsA(isA<TestFailure>()));
    });

    testWidgets('Arabic really lays out right-to-left', (tester) async {
      await pumpUi(
        tester,
        const Text('x'),
        scaffold: true,
        locale: const Locale('ar'),
      );
      expectDirection(tester, const Locale('ar'));
      expect(
        () => expectDirection(tester, const Locale('en')),
        throwsA(isA<TestFailure>()),
      );
    });
  });

  // ───────────────────────── ChildrenSection / ChildTile ─────────────────────────

  group('ChildrenSection', () {
    final scenarios = <String, ChildrenListState>{
      'no children, not linked (offers "Link to a parent")':
          const ChildrenListState(loaded: true),
      'two children, one waiting on a request': ChildrenListState(
        role: FamilyRole.parent,
        loaded: true,
        children: [
          kid('c1', 'Sara Al-Qahtani', pending: true),
          kid('c2', 'Mohammed', card: CardStatus.paused),
        ],
      ),
      'huge balances and a very long name': ChildrenListState(
        role: FamilyRole.parent,
        loaded: true,
        children: [
          kid(
            'c1',
            'سارة بنت عبدالرحمن بن محمد القحطاني الأول',
            balance: 99999999,
            spent: 12345678,
            pending: true,
          ),
        ],
      ),
      'offline with cached children': ChildrenListState(
        role: FamilyRole.parent,
        loaded: true,
        errorCode: 'OFFLINE',
        syncedAt: DateTime.now().subtract(const Duration(minutes: 20)),
        children: [kid('c1', 'Sara')],
      ),
    };

    for (final locale in kLocales) {
      for (final entry in scenarios.entries) {
        testWidgets('${entry.key} in ${locale.languageCode} at 2x text', (
          tester,
        ) async {
          await pumpUi(
            tester,
            const ChildrenSection(),
            providers: [
              BlocProvider<ChildrenListCubit>.value(
                value: stub(FakeChildrenList(), entry.value),
              ),
            ],
            locale: locale,
            textScale: 2.0,
            scaffold: true,
          );
          expectHealthyScreen(tester, locale);
        });
      }
    }

    for (final locale in kLocales) {
      testWidgets(
        'shows the children, the add button and the pending badge (${locale.languageCode})',
        (tester) async {
          final cubit = stub(
            FakeChildrenList(),
            ChildrenListState(
              role: FamilyRole.parent,
              loaded: true,
              children: [
                kid('c1', 'Sara', pending: true),
                kid('c2', 'Mohammed'),
              ],
            ),
          );
          await pumpUi(
            tester,
            const ChildrenSection(),
            providers: [BlocProvider<ChildrenListCubit>.value(value: cubit)],
            locale: locale,
            scaffold: true,
          );
          expect(find.byType(ChildTile), findsNWidgets(2));
          expect(
            find.text(tr(locale, 'allowance.children.title')),
            findsOneWidget,
          );
          expect(
            find.text(tr(locale, 'allowance.children.add')),
            findsOneWidget,
          );
          expect(
            find.text(tr(locale, 'allowance.children.pending')),
            findsOneWidget,
          );
          expect(
            find.byTooltip(tr(locale, 'allowance.children.requests')),
            findsOneWidget,
          );
          // A parent is not offered "Link to a parent".
          expect(
            find.text(tr(locale, 'allowance.children.linkToParent')),
            findsNothing,
          );
        },
      );
    }

    testWidgets(
      'amounts use the same digits in Arabic as in English (the app’s convention)',
      (tester) async {
        final cubit = stub(
          FakeChildrenList(),
          ChildrenListState(
            role: FamilyRole.parent,
            loaded: true,
            children: [kid('c1', 'Sara')],
          ),
        );
        await pumpUi(
          tester,
          const ChildrenSection(),
          providers: [BlocProvider<ChildrenListCubit>.value(value: cubit)],
          locale: const Locale('ar'),
          scaffold: true,
        );
        expect(
          find.text('175.50 ${tr(const Locale('ar'), 'allowance.currency')}'),
          findsOneWidget,
        );
        expect(
          find.text('25.00 ${tr(const Locale('ar'), 'allowance.currency')}'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'a role-none user is offered "Link to a parent", with a chevron that mirrors in RTL',
      (tester) async {
        final cubit = stub(
          FakeChildrenList(),
          const ChildrenListState(loaded: true),
        );
        await pumpUi(
          tester,
          const ChildrenSection(),
          providers: [BlocProvider<ChildrenListCubit>.value(value: cubit)],
          locale: const Locale('ar'),
          scaffold: true,
        );
        expect(
          find.text(tr(const Locale('ar'), 'allowance.children.linkToParent')),
          findsOneWidget,
        );
        expect(
          find.text(tr(const Locale('ar'), 'allowance.children.empty')),
          findsOneWidget,
        );
        final chevron = tester.widget<Icon>(find.byIcon(Icons.chevron_right));
        expect(chevron.icon!.matchTextDirection, isTrue);
      },
    );

    testWidgets('with 10 children the add button is gone (FR-005)', (
      tester,
    ) async {
      final cubit = stub(
        FakeChildrenList(),
        ChildrenListState(
          role: FamilyRole.parent,
          loaded: true,
          children: [for (var i = 0; i < 10; i++) kid('c$i', 'Kid $i')],
        ),
      );
      await pumpUi(
        tester,
        const ChildrenSection(),
        providers: [BlocProvider<ChildrenListCubit>.value(value: cubit)],
        scaffold: true,
        height: 2400,
      );
      expect(find.byType(ChildTile), findsNWidgets(10));
      expect(
        find.text(tr(const Locale('en'), 'allowance.children.add')),
        findsNothing,
      );
    });

    // Each tap lands on its own screen. (Static routes come before `:childId`, as in the app.)
    Future<List<String>> tapAndCollect(
      WidgetTester tester,
      Future<void> Function() tap,
    ) async {
      final seen = <String>[];
      final cubit = stub(
        FakeChildrenList(),
        ChildrenListState(
          role: FamilyRole.parent,
          loaded: true,
          children: [kid('c1', 'Sara', pending: true)],
        ),
      );
      await pumpUi(
        tester,
        const ChildrenSection(),
        providers: [BlocProvider<ChildrenListCubit>.value(value: cubit)],
        scaffold: true,
        extraRoutes: {
          AppRouterNameStub.add: (_) {
            seen.add('add');
            return const Scaffold();
          },
          AppRouterNameStub.requests: (_) {
            seen.add('requests');
            return const Scaffold();
          },
          '/wallet/children/:childId': (c) {
            seen.add('child');
            return const Scaffold();
          },
        },
      );
      await tap();
      await tester.pumpAndSettle();
      return seen;
    }

    testWidgets('“Add child” opens the QR screen', (tester) async {
      final seen = await tapAndCollect(
        tester,
        () => tester.tap(
          find.text(tr(const Locale('en'), 'allowance.children.add')),
        ),
      );
      expect(seen, ['add']);
    });

    testWidgets('the inbox button opens the requests screen', (tester) async {
      final seen = await tapAndCollect(
        tester,
        () => tester.tap(
          find.byTooltip(tr(const Locale('en'), 'allowance.children.requests')),
        ),
      );
      expect(seen, ['requests']);
    });

    testWidgets('a child row opens that child', (tester) async {
      final seen = await tapAndCollect(
        tester,
        () => tester.tap(find.byType(ChildTile)),
      );
      expect(seen, ['child']);
    });
  });

  group('ChildAvatar and CardStatusBadge', () {
    for (final locale in kLocales) {
      testWidgets(
        'the initial and every card status render (${locale.languageCode}, 2x)',
        (tester) async {
          await pumpUi(
            tester,
            Column(
              children: [
                const ChildAvatar(name: 'سارة'),
                const ChildAvatar(name: ''),
                for (final s in CardStatus.values) CardStatusBadge(status: s),
              ],
            ),
            scaffold: true,
            locale: locale,
            textScale: 2.0,
          );
          expectHealthyScreen(tester, locale);
          for (final s in CardStatus.values) {
            expect(
              find.text(tr(locale, 'allowance.cardStatus.${s.wireName}')),
              findsOneWidget,
            );
          }
          expect(find.text('?'), findsOneWidget);
        },
      );
    }
  });

  // ───────────────────────── QrCountdown ─────────────────────────

  group('QrCountdown', () {
    testWidgets('formats mm:ss, never negative', (tester) async {
      expect(formatCountdown(const Duration(minutes: 9, seconds: 5)), '09:05');
      expect(formatCountdown(Duration.zero), '00:00');
      expect(formatCountdown(const Duration(seconds: -3)), '00:00');
      expect(formatCountdown(const Duration(minutes: 10)), '10:00');
    });

    for (final locale in kLocales) {
      testWidgets(
        'renders the QR and the time, left-to-right digits, in ${locale.languageCode} at 2x',
        (tester) async {
          await pumpUi(
            tester,
            const QrCountdown(
              payload: 'cirochat://family/link?c=abc',
              remaining: Duration(minutes: 3, seconds: 7),
            ),
            scaffold: true,
            locale: locale,
            textScale: 2.0,
          );
          expectHealthyScreen(tester, locale);
          expect(find.byType(QrImageView), findsOneWidget);
          expect(
            Directionality.of(tester.element(find.text('03:07'))),
            TextDirection.ltr,
          );
        },
      );
    }
  });

  // ───────────────────────── CategoryChips ─────────────────────────

  group('CategoryChips', () {
    for (final locale in kLocales) {
      testWidgets(
        'all categories wrap without overflow in ${locale.languageCode} at 2x',
        (tester) async {
          await pumpUi(
            tester,
            CategoryChips(
              blocked: {
                SpendingCategory.gaming,
                SpendingCategory.entertainment,
              },
              onChanged: (_) {},
            ),
            scaffold: true,
            locale: locale,
            textScale: 2.0,
          );
          expectHealthyScreen(tester, locale);
          for (final c in SpendingCategory.values) {
            expect(
              find.text(tr(locale, 'allowance.categories.${c.wireName}')),
              findsOneWidget,
              reason: c.wireName,
            );
          }
          expect(
            find.text(tr(locale, 'allowance.settings.alwaysBlocked')),
            findsOneWidget,
          );
        },
      );
    }

    testWidgets(
      'toggling a chip reports the new set; always-blocked chips are locked and not toggles',
      (tester) async {
        Set<SpendingCategory>? changed;
        await pumpUi(
          tester,
          CategoryChips(
            blocked: {SpendingCategory.gaming},
            onChanged: (next) => changed = next,
          ),
          scaffold: true,
        );
        await tester.tap(
          find.text(tr(const Locale('en'), 'allowance.categories.shopping')),
        );
        expect(changed, {SpendingCategory.gaming, SpendingCategory.shopping});
        await tester.tap(
          find.text(tr(const Locale('en'), 'allowance.categories.gaming')),
        );
        expect(changed, <SpendingCategory>{});
        changed = null;
        await tester.tap(
          find.text(tr(const Locale('en'), 'allowance.categories.gambling')),
        );
        expect(changed, isNull);
        expect(find.byIcon(Icons.lock_outline), findsNWidgets(3));
        expect(find.byType(Chip), findsNWidgets(3));
      },
    );

    testWidgets('read-only shows only what is blocked and cannot be toggled', (
      tester,
    ) async {
      Set<SpendingCategory>? changed;
      await pumpUi(
        tester,
        CategoryChips(
          blocked: {SpendingCategory.gaming},
          readOnly: true,
          onChanged: (next) => changed = next,
        ),
        scaffold: true,
      );
      expect(find.byType(FilterChip), findsOneWidget);
      await tester.tap(
        find.text(tr(const Locale('en'), 'allowance.categories.gaming')),
      );
      expect(changed, isNull);
      expect(
        tester.widget<FilterChip>(find.byType(FilterChip)).onSelected,
        isNull,
      );
    });
  });

  // ───────────────────────── MoneyActionSheet / amount entry ─────────────────────────

  group('MoneyActionSheet', () {
    for (final locale in kLocales) {
      for (final action in MoneyAction.values) {
        testWidgets(
          '${action.name} renders in ${locale.languageCode} at 2x text without overflow',
          (tester) async {
            await pumpUi(
              tester,
              MoneyActionSheet(
                action: action,
                childName: 'Sara Al-Qahtani',
                max: const Money(5000),
                onSubmitted: (_) {},
              ),
              scaffold: true,
              locale: locale,
              textScale: 2.0,
              height: 1800,
            );
            expectHealthyScreen(tester, locale);
          },
        );
      }
    }

    testWidgets(
      'the numpad builds an amount with at most 2 decimals and submits integer halalas',
      (tester) async {
        Money? submitted;
        await pumpUi(
          tester,
          MoneyActionSheet(
            action: MoneyAction.topUp,
            childName: 'Sara',
            onSubmitted: (m) => submitted = m,
          ),
          scaffold: true,
          height: 1200,
        );
        for (final key in ['1', '2']) {
          await tester.tap(find.text(key));
        }
        await tester.tap(find.text('.'));
        for (final key in ['5', '0', '9']) {
          await tester.tap(find.text(key)); // the third decimal is ignored
        }
        await tester.pump();
        expect(
          find.text('12.50 ${tr(const Locale('en'), 'allowance.currency')}'),
          findsOneWidget,
        );
        await tester.tap(find.byIcon(Icons.arrow_forward));
        expect(submitted, const Money(1250));
        expect(submitted!.halalas, 1250);
      },
    );

    testWidgets(
      'zero is refused with localized text and nothing is submitted',
      (tester) async {
        Money? submitted;
        await pumpUi(
          tester,
          MoneyActionSheet(
            action: MoneyAction.topUp,
            childName: 'Sara',
            onSubmitted: (m) => submitted = m,
          ),
          scaffold: true,
          height: 1200,
        );
        await tester.tap(find.byIcon(Icons.arrow_forward));
        await tester.pump();
        expect(
          find.text(tr(const Locale('en'), 'allowance.amount.invalid')),
          findsOneWidget,
        );
        expect(submitted, isNull);
      },
    );

    for (final locale in kLocales) {
      testWidgets(
        'US6-3: a pull-back above the child’s balance is refused in the sheet (${locale.languageCode})',
        (tester) async {
          Money? submitted;
          await pumpUi(
            tester,
            MoneyActionSheet(
              action: MoneyAction.pullBack,
              childName: 'Sara',
              max: const Money(5000),
              onSubmitted: (m) => submitted = m,
            ),
            scaffold: true,
            locale: locale,
            height: 1200,
          );
          for (final key in ['5', '0']) {
            await tester.tap(find.text(key));
          }
          await tester.tap(find.text('.'));
          await tester.tap(find.text('1'));
          await tester.tap(find.byIcon(Icons.arrow_forward)); // 50.1 > 50.00
          await tester.pump();
          expect(
            find.text(
              tr(locale, 'allowance.errors.AMOUNT_EXCEEDS_CHILD_BALANCE'),
            ),
            findsOneWidget,
          );
          expect(submitted, isNull);
          expect(
            find.textContaining('50.00'),
            findsWidgets,
          ); // the maximum is shown
        },
      );
    }

    testWidgets('a top-up has no maximum', (tester) async {
      Money? submitted;
      await pumpUi(
        tester,
        MoneyActionSheet(
          action: MoneyAction.topUp,
          childName: 'Sara',
          max: const Money(5000),
          onSubmitted: (m) => submitted = m,
        ),
        scaffold: true,
        height: 1200,
      );
      for (final key in ['9', '9', '9']) {
        await tester.tap(find.text(key));
      }
      await tester.tap(find.byIcon(Icons.arrow_forward));
      expect(submitted, const Money(99900));
    });

    testWidgets(
      'showMoneyActionSheet returns the amount (modal route, 2x text, Arabic)',
      (tester) async {
        Money? result;
        await pumpUi(
          tester,
          Builder(
            builder: (context) => TextButton(
              onPressed: () async => result = await showMoneyActionSheet(
                context,
                action: MoneyAction.topUp,
                childName: 'سارة',
              ),
              child: const Text('open'),
            ),
          ),
          scaffold: true,
          locale: const Locale('ar'),
          textScale: 2.0,
          height: 1800,
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        expectNoOverflow(tester);
        await tester.tap(find.text('7'));
        await tester.tap(find.byIcon(Icons.arrow_forward));
        await tester.pumpAndSettle();
        expect(result, const Money(700));
      },
    );
  });

  group('AmountTextField', () {
    for (final locale in kLocales) {
      testWidgets(
        'label, helper, error and currency suffix render in ${locale.languageCode} at 2x',
        (tester) async {
          await pumpUi(
            tester,
            AmountTextField(
              controller: TextEditingController(text: '300.00'),
              label: tr(locale, 'allowance.settings.monthlyAmount'),
              helperText: tr(locale, 'allowance.settings.monthlyAmountHint'),
              errorText: tr(locale, 'allowance.amount.invalid'),
            ),
            scaffold: true,
            locale: locale,
            textScale: 2.0,
          );
          expectHealthyScreen(tester, locale);
          expect(find.text(tr(locale, 'allowance.currency')), findsOneWidget);
        },
      );
    }

    test(
      'validateAmountText: up to 7 whole digits, 2 decimals, zero only when allowed',
      () {
        expect(validateAmountText('25'), isNull);
        expect(validateAmountText('25.5'), isNull);
        expect(validateAmountText('25.55'), isNull);
        expect(validateAmountText('25.555'), 'allowance.amount.invalid');
        expect(validateAmountText('12345678'), 'allowance.amount.invalid');
        expect(validateAmountText(''), 'allowance.amount.invalid');
        expect(validateAmountText('-5'), 'allowance.amount.invalid');
        expect(validateAmountText('1e3'), 'allowance.amount.invalid');
        expect(validateAmountText('0'), 'allowance.amount.zero');
        expect(validateAmountText('0', allowZero: true), isNull);
        expect(
          validateAmountText('٢٥٫٥٠'),
          isNull,
        ); // Arabic-Indic digits from an Arabic keyboard
      },
    );
  });

  // ───────────────────────── PayNowBanner ─────────────────────────

  group('PayNowBanner', () {
    FailedPayout payout(PayoutFailureReason reason) => FailedPayout(
      payoutId: 'p1',
      month: '2026-11',
      amount: const Money(30000),
      failureReason: reason,
      payableUntil: '2026-12-14T21:00:00.000Z',
    );

    for (final locale in kLocales) {
      for (final reason in PayoutFailureReason.values) {
        testWidgets(
          '${reason.name} renders in ${locale.languageCode} at 2x text without overflow',
          (tester) async {
            await pumpUi(
              tester,
              PayNowBanner(
                payout: payout(reason),
                childName: 'Sara Al-Qahtani',
                onPay: () {},
              ),
              scaffold: true,
              locale: locale,
              textScale: 2.0,
            );
            expectHealthyScreen(tester, locale);
            expect(
              find.text(tr(locale, 'allowance.payNow.button')),
              findsOneWidget,
            );
          },
        );
      }
    }

    testWidgets(
      'a short wallet says so; a problem on Ciro’s side never mentions funds',
      (tester) async {
        final en = const Locale('en');
        await pumpUi(
          tester,
          PayNowBanner(
            payout: payout(PayoutFailureReason.insufficientFunds),
            childName: 'Sara',
            onPay: () {},
          ),
          scaffold: true,
        );
        expect(
          find.text(
            tr(
              en,
              'allowance.payNow.insufficientFunds',
              args: {
                'name': 'Sara',
                'amount': '300.00 ${tr(en, 'allowance.currency')}',
              },
            ),
          ),
          findsOneWidget,
        );
        await pumpUi(
          tester,
          PayNowBanner(
            payout: payout(PayoutFailureReason.serviceUnavailable),
            childName: 'Sara',
            onPay: () {},
          ),
          scaffold: true,
        );
        final system = tr(en, 'allowance.payNow.serviceUnavailable');
        expect(system.toLowerCase(), isNot(contains('fund')));
        expect(system.toLowerCase(), isNot(contains('wallet')));
        expect(
          find.text(
            tr(
              en,
              'allowance.payNow.serviceUnavailable',
              args: {
                'name': 'Sara',
                'amount': '300.00 ${tr(en, 'allowance.currency')}',
              },
            ),
          ),
          findsOneWidget,
        );
        expect(
          tr(const Locale('ar'), 'allowance.payNow.serviceUnavailable'),
          isNot(contains('رصيد')),
        );
      },
    );

    testWidgets(
      'shows the last day it can still be paid, and Pay now is wired and disabled while busy',
      (tester) async {
        var paid = 0;
        await pumpUi(
          tester,
          PayNowBanner(
            payout: payout(PayoutFailureReason.insufficientFunds),
            childName: 'Sara',
            onPay: () => paid++,
          ),
          scaffold: true,
        );
        expect(
          find.textContaining('Dec'),
          findsOneWidget,
        ); // 2026-12-14T21:00Z is 00:00 on the 15th in Riyadh: last day is the 14th/15th
        await tester.tap(
          find.text(tr(const Locale('en'), 'allowance.payNow.button')),
        );
        expect(paid, 1);
        await pumpUi(
          tester,
          PayNowBanner(
            payout: payout(PayoutFailureReason.insufficientFunds),
            childName: 'Sara',
            busy: true,
            onPay: () => paid++,
          ),
          scaffold: true,
        );
        expect(
          tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
          isNull,
        );
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
      },
    );

    test('lastPayableDay is a minute before the next payout date, or null', () {
      expect(PayNowBanner.lastPayableDay(null), isNull);
      expect(PayNowBanner.lastPayableDay('garbage'), isNull);
      final day = PayNowBanner.lastPayableDay('2026-12-14T21:00:00.000Z')!;
      expect(day.toUtc(), DateTime.utc(2026, 12, 14, 20, 59));
    });
  });

  // ───────────────────────── ParentBalanceCard ─────────────────────────

  group('ParentBalanceCard (FR-026)', () {
    final wallet = ParentWallet(
      accountId: 'a1',
      balance: const Money(123456),
      syncedAt: DateTime.now().subtract(const Duration(minutes: 30)),
    );
    final states = <String, ParentWalletState>{
      'loading': const ParentWalletState(),
      'balance': ParentWalletState(wallet: wallet, loaded: true),
      'offline with the cached balance': ParentWalletState(
        wallet: wallet,
        loaded: true,
        errorCode: 'OFFLINE',
      ),
      'error and no cached balance': const ParentWalletState(
        loaded: true,
        errorCode: 'LEDGER_UNAVAILABLE',
      ),
      'a very large balance': ParentWalletState(
        wallet: ParentWallet(
          accountId: 'a1',
          balance: const Money(99999999999),
        ),
        loaded: true,
      ),
    };

    for (final locale in kLocales) {
      for (final entry in states.entries) {
        testWidgets('${entry.key} in ${locale.languageCode} at 2x text', (
          tester,
        ) async {
          await pumpUi(
            tester,
            ParentBalanceCard(
              state: entry.value,
              visible: true,
              onToggleVisibility: () {},
            ),
            scaffold: true,
            locale: locale,
            textScale: 2.0,
          );
          expectHealthyScreen(tester, locale);
        });
      }
    }

    for (final locale in kLocales) {
      testWidgets(
        'shows the real balance with two decimals and the currency (${locale.languageCode})',
        (tester) async {
          await pumpUi(
            tester,
            ParentBalanceCard(
              state: ParentWalletState(wallet: wallet, loaded: true),
              visible: true,
              onToggleVisibility: () {},
            ),
            scaffold: true,
            locale: locale,
          );
          expect(
            find.text('1,234.56 ${tr(locale, 'allowance.currency')}'),
            findsOneWidget,
          );
        },
      );
    }

    testWidgets(
      'the eye hides the balance and calls back; before the first load there is a spinner and no amount',
      (tester) async {
        var toggled = 0;
        await pumpUi(
          tester,
          ParentBalanceCard(
            state: ParentWalletState(wallet: wallet, loaded: true),
            visible: false,
            onToggleVisibility: () => toggled++,
          ),
          scaffold: true,
        );
        expect(find.text('****'), findsOneWidget);
        expect(find.byIcon(Icons.visibility_off), findsOneWidget);
        await tester.tap(find.byType(IconButton));
        expect(toggled, 1);
        await pumpUi(
          tester,
          ParentBalanceCard(
            state: const ParentWalletState(),
            visible: true,
            onToggleVisibility: () {},
          ),
          scaffold: true,
        );
        expect(find.byType(CircularProgressIndicator), findsOneWidget);
      },
    );

    testWidgets('offline shows the cached balance with its “Updated …” time', (
      tester,
    ) async {
      await pumpUi(
        tester,
        ParentBalanceCard(
          state: ParentWalletState(
            wallet: wallet,
            loaded: true,
            errorCode: 'OFFLINE',
          ),
          visible: true,
          onToggleVisibility: () {},
        ),
        scaffold: true,
      );
      expect(
        find.text('1,234.56 ${tr(const Locale('en'), 'allowance.currency')}'),
        findsOneWidget,
      );
      expect(find.textContaining('Updated'), findsOneWidget);
    });

    for (final locale in kLocales) {
      testWidgets(
        'a failed refresh shows only localized text, never the backend message (${locale.languageCode})',
        (tester) async {
          final repository = MockAllowanceRepository();
          when(
            () => repository.watchParentWallet(),
          ).thenAnswer((_) => const Stream<ParentWallet?>.empty());
          when(() => repository.refreshMyWallet()).thenAnswer(
            (_) async => const Left(
              ServerFailure(kNasty, code: 'NEW_BACKEND_CODE', statusCode: 500),
            ),
          );
          final cubit = ParentWalletCubit(repository);
          addTearDown(cubit.close);
          await pumpUi(
            tester,
            BlocBuilder<ParentWalletCubit, ParentWalletState>(
              bloc: cubit,
              builder: (context, state) => ParentBalanceCard(
                state: state,
                visible: true,
                onToggleVisibility: () {},
              ),
            ),
            scaffold: true,
            locale: locale,
          );
          cubit.start();
          await tester.pump();
          await tester.pump();
          expectNoRawMessage(tester, kNasty);
          expectNoRawMessage(tester, 'NEW_BACKEND_CODE');
          expect(
            find.text(tr(locale, 'allowance.errors.generic')),
            findsOneWidget,
          );
          expect(find.text('—'), findsOneWidget);
        },
      );
    }
  });

  // ───────────────────────── DevToolsTapTarget ─────────────────────────

  group('DevToolsTapTarget (FR-060)', () {
    testWidgets(
      'seven quick taps open the simulator only in dev builds; production builds carry no entry',
      (tester) async {
        var opened = 0;
        await pumpUi(
          tester,
          const DevToolsTapTarget(
            child: SizedBox(width: 100, height: 100, child: Text('LOGO')),
          ),
          scaffold: true,
          extraRoutes: {
            AppRouterNameStub.simulator: (_) {
              opened++;
              return const Scaffold(body: Text('SIMULATOR'));
            },
          },
        );
        expect(find.text('LOGO'), findsOneWidget);
        if (AppConstants.kDevTools) {
          for (var i = 0; i < 6; i++) {
            await tester.tap(find.text('LOGO'));
          }
          await tester.pump();
          expect(opened, 0, reason: 'six taps are not enough');
          await tester.tap(find.text('LOGO'));
          await tester.pumpAndSettle();
          expect(find.text('SIMULATOR'), findsOneWidget);
        } else {
          expect(
            find
                .byType(GestureDetector)
                .evaluate()
                .where(
                  (e) =>
                      e.widget is GestureDetector &&
                      (e.widget as GestureDetector).onTap != null &&
                      e.findAncestorWidgetOfExactType<DevToolsTapTarget>() !=
                          null,
                ),
            isEmpty,
          );
          for (var i = 0; i < 10; i++) {
            await tester.tap(find.text('LOGO'));
          }
          await tester.pumpAndSettle();
          expect(opened, 0);
          expect(find.text('SIMULATOR'), findsNothing);
        }
      },
    );
  });
}

/// The route strings the widgets push to (mirrors AppRouterName; the test only needs the paths).
class AppRouterNameStub {
  static const add = '/wallet/children/add';
  static const requests = '/wallet/children/requests';
  static const simulator = '/wallet/dev/allowance-simulator';
}
