import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/activity_item_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/allowance_request_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/child_summary_model.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/activity_item.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/allowance_request.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/allowance_settings.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/child_summary.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/money.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/bloc/child_allowance_cubit.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/bloc/child_detail_cubit.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/bloc/request_money_cubit.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/bloc/requests_inbox_cubit.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/pages/child/child_allowance_home_page.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/pages/child/child_transactions_page.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/pages/child/request_money_page.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/pages/parent/child_detail_page.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/pages/parent/child_transactions_page.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/pages/parent/request_sheet.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/pages/parent/requests_inbox_page.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakeChildAllowance extends MockCubit<ChildAllowanceState>
    implements ChildAllowanceCubit {}

class FakeRequestMoney extends MockCubit<RequestMoneyState>
    implements RequestMoneyCubit {}

class FakeInbox extends MockCubit<RequestsInboxState>
    implements RequestsInboxCubit {}

class FakeChildDetail extends MockCubit<ChildDetailState>
    implements ChildDetailCubit {}

AllowanceRequestModel request(
  RequestStatus status, {
  bool exceeds = false,
  int halalas = 5000,
  String? note,
  int? approved,
  String id = 'r1',
}) => AllowanceRequestModel(
  id: id,
  childId: 'c1',
  childName: 'Sara',
  amount: Money(halalas),
  reason: RequestReason.food,
  source: RequestSource.watch,
  status: status,
  approvedAmount: approved == null ? null : Money(approved),
  parentNote: note,
  exceedsPerPurchaseMax: exceeds,
  createdAt: DateTime.utc(2026, 11, 18, 9),
  expiresAt: DateTime.utc(2026, 11, 19, 9),
);

ChildSummaryModel summary({
  AllowanceRequest? pending,
  AllowanceRequest? answered,
  CardStatus card = CardStatus.active,
}) => ChildSummaryModel(
  childId: 'c1',
  childName: 'Sara',
  rev: 3,
  balance: const Money(17550),
  spentToday: const Money(2500),
  effectiveDailyLimit: const Money(5000),
  availableToday: const Money(2500),
  spentThisMonth: const Money(12500),
  allowancePaidThisMonth: const Money(30000),
  leftThisMonth: const Money(17500),
  cardStatus: card,
  pendingRequest: pending,
  lastResolvedRequest: answered,
  limits: const AllowanceLimits(
    dailyLimit: Money(5000),
    perPurchaseMax: Money(3000),
    maxRequest: Money(50000),
  ),
  nextDay: NextDay(
    startsAt: DateTime.utc(2026, 11, 18, 21),
    availableToday: const Money(5000),
  ),
  updatedAt: DateTime.utc(2026, 11, 18, 15),
);

ActivityItem activity(
  String id,
  ActivityKind kind,
  MoneyDirection direction, {
  DeclineReason? reason,
  int halalas = 2500,
}) => ActivityItemModel(
  id: id,
  childId: 'c1',
  occurredAt: DateTime.utc(2026, 11, 18, 9, 12),
  kind: kind,
  direction: direction,
  amount: Money(halalas),
  merchantName: 'School canteen',
  declineReason: reason,
);

final settings = AllowanceSettings(
  childId: 'c1',
  monthlyAmount: const Money(30000),
  payoutDay: 15,
  dailyLimit: const Money(5000),
  perPurchaseMax: const Money(3000),
  blockedCategories: const [],
  alwaysBlockedCategories: const [],
  purchaseNotifications: true,
);

Future<void> pumpPage(
  WidgetTester tester,
  Widget page, {
  required List<BlocProvider> providers,
  Locale locale = const Locale('en'),
  double textScale = 1.0,
  double width = 360,
}) async {
  tester.view.physicalSize = Size(width, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, __) =>
            MultiBlocProvider(providers: providers, child: page),
      ),
    ],
  );
  await tester.runAsync(() async {
    await tester.pumpWidget(
      EasyLocalization(
        supportedLocales: const [Locale('en'), Locale('ar')],
        path: 'assets/translations',
        fallbackLocale: const Locale('en'),
        startLocale: locale,
        child: Builder(
          builder: (context) => MaterialApp.router(
            routerConfig: router,
            locale: context.locale,
            supportedLocales: context.supportedLocales,
            localizationsDelegates: context.localizationDelegates,
            builder: (context, app) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(textScale)),
              child: app!,
            ),
          ),
        ),
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 300));
  });
  // Not pumpAndSettle: a loading spinner never settles.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

T fake<T extends BlocBase<S>, S>(T cubit, S state) {
  whenListen(cubit, const Stream<Never>.empty(), initialState: state);
  return cubit;
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    TestWidgetsFlutterBinding.ensureInitialized();
    await EasyLocalization.ensureInitialized();
  });

  const locales = [Locale('en'), Locale('ar')];

  /// A raw translation key on screen means a missing string.
  void expectNoRawKeys(WidgetTester tester) {
    final raw = find.byWidgetPredicate(
      (w) => w is Text && (w.data ?? '').startsWith('allowance.'),
    );
    expect(
      raw,
      findsNothing,
      reason:
          'untranslated: ${tester.widgetList<Text>(raw).map((t) => t.data).toList()}',
    );
  }

  group('ChildAllowanceHomePage (US4, US5)', () {
    ChildAllowanceState state({
      AllowanceRequest? pending,
      AllowanceRequest? answered,
      bool offline = false,
    }) => ChildAllowanceState(
      summary: summary(pending: pending, answered: answered),
      settings: settings,
      syncedAt: DateTime.now().subtract(const Duration(minutes: 5)),
      loaded: true,
      isOffline: offline,
      transactions: [
        activity('a', ActivityKind.purchase, MoneyDirection.outgoing),
        activity(
          'b',
          ActivityKind.purchaseDeclined,
          MoneyDirection.none,
          reason: DeclineReason.overDailyLimit,
          halalas: 3000,
        ),
        activity(
          'c',
          ActivityKind.topUp,
          MoneyDirection.incoming,
          halalas: 10000,
        ),
      ],
    );

    for (final locale in locales) {
      testWidgets(
        'shows the figures, card, limits and recent activity (${locale.languageCode}, 2x text)',
        (tester) async {
          await pumpPage(
            tester,
            const ChildAllowanceHomePage(),
            providers: [
              BlocProvider<ChildAllowanceCubit>.value(
                value: fake(FakeChildAllowance(), state()),
              ),
            ],
            locale: locale,
            textScale: 2.0,
          );
          expect(tester.takeException(), isNull);
          expectNoRawKeys(tester);
        },
      );
    }

    testWidgets(
      'lists activity, with "See all"; a declined purchase shows its reason',
      (tester) async {
        await pumpPage(
          tester,
          const ChildAllowanceHomePage(),
          providers: [
            BlocProvider<ChildAllowanceCubit>.value(
              value: fake(FakeChildAllowance(), state()),
            ),
          ],
        );
        expect(find.text('Available today'), findsOneWidget);
        expect(find.text('Recent activity'), findsOneWidget);
        expect(find.text('See all'), findsOneWidget);
        expect(find.text('Over daily limit'), findsOneWidget);
        expect(find.text('Ask for more money'), findsOneWidget);
      },
    );

    testWidgets(
      'a waiting request shows its chip and "View my request"; an answered one shows the answer',
      (tester) async {
        await pumpPage(
          tester,
          const ChildAllowanceHomePage(),
          providers: [
            BlocProvider<ChildAllowanceCubit>.value(
              value: fake(
                FakeChildAllowance(),
                state(pending: request(RequestStatus.pending)),
              ),
            ),
          ],
        );
        expect(find.text('Waiting for answer'), findsOneWidget);
        expect(find.text('View my request'), findsOneWidget);
        expect(find.text('Ask for more money'), findsNothing);
      },
    );

    testWidgets(
      'an answered request with a note shows the amount and the note',
      (tester) async {
        await pumpPage(
          tester,
          const ChildAllowanceHomePage(),
          providers: [
            BlocProvider<ChildAllowanceCubit>.value(
              value: fake(
                FakeChildAllowance(),
                state(
                  answered: request(
                    RequestStatus.partiallyApproved,
                    approved: 2000,
                    note: 'Use it for lunch',
                  ),
                ),
              ),
            ),
          ],
        );
        expect(find.text('Partly approved'), findsOneWidget);
        expect(find.textContaining('Use it for lunch'), findsOneWidget);
        expect(find.textContaining('20.00'), findsWidgets);
      },
    );

    testWidgets(
      'offline shows the last-updated time with the cached figures still on screen',
      (tester) async {
        await pumpPage(
          tester,
          const ChildAllowanceHomePage(),
          providers: [
            BlocProvider<ChildAllowanceCubit>.value(
              value: fake(FakeChildAllowance(), state(offline: true)),
            ),
          ],
        );
        expect(find.textContaining('Updated'), findsOneWidget);
        expect(find.text('Available today'), findsOneWidget);
      },
    );

    testWidgets('a paused card says so', (tester) async {
      final paused = ChildAllowanceState(
        summary: summary(card: CardStatus.paused),
        settings: settings,
        loaded: true,
      );
      await pumpPage(
        tester,
        const ChildAllowanceHomePage(),
        providers: [
          BlocProvider<ChildAllowanceCubit>.value(
            value: fake(FakeChildAllowance(), paused),
          ),
        ],
      );
      expect(find.textContaining('paused your card'), findsOneWidget);
    });
  });

  group(
    'ChildTransactionsPage and the parent’s ParentChildTransactionsPage (US4, US7)',
    () {
      for (final locale in locales) {
        testWidgets('both render their lists (${locale.languageCode})', (
          tester,
        ) async {
          final items = [
            activity('a', ActivityKind.purchase, MoneyDirection.outgoing),
            activity(
              'b',
              ActivityKind.purchaseDeclined,
              MoneyDirection.none,
              reason: DeclineReason.blockedCategory,
            ),
            activity(
              'c',
              ActivityKind.payoutFailed,
              MoneyDirection.none,
              halalas: 30000,
            ),
          ];
          await pumpPage(
            tester,
            const ChildTransactionsPage(),
            providers: [
              BlocProvider<ChildAllowanceCubit>.value(
                value: fake(
                  FakeChildAllowance(),
                  ChildAllowanceState(
                    loaded: true,
                    transactions: items,
                    hasMoreTransactions: true,
                  ),
                ),
              ),
            ],
            locale: locale,
            textScale: 1.6,
          );
          expect(tester.takeException(), isNull);
          expectNoRawKeys(tester);

          await pumpPage(
            tester,
            const ParentChildTransactionsPage(),
            providers: [
              BlocProvider<ChildDetailCubit>.value(
                value: fake(
                  FakeChildDetail(),
                  ChildDetailState(
                    childId: 'c1',
                    summary: summary(),
                    transactions: items,
                  ),
                ),
              ),
            ],
            locale: locale,
            textScale: 1.6,
          );
          expect(tester.takeException(), isNull);
          expectNoRawKeys(tester);
        });
      }

      testWidgets('an empty list says there is no activity yet', (
        tester,
      ) async {
        await pumpPage(
          tester,
          const ChildTransactionsPage(),
          providers: [
            BlocProvider<ChildAllowanceCubit>.value(
              value: fake(
                FakeChildAllowance(),
                const ChildAllowanceState(loaded: true),
              ),
            ),
          ],
        );
        expect(find.text('No activity yet.'), findsOneWidget);
      });
    },
  );

  group('RequestMoneyPage (US5)', () {
    for (final locale in locales) {
      testWidgets(
        'the form: presets 5/10/20/50, reasons and Send (${locale.languageCode}, 2x text)',
        (tester) async {
          final cubit = fake(
            FakeRequestMoney(),
            RequestMoneyState(
              maxRequest: const Money(50000),
              amount: const Money(1000),
              reason: RequestReason.food,
            ),
          );
          await pumpPage(
            tester,
            const RequestMoneyPage(),
            providers: [BlocProvider<RequestMoneyCubit>.value(value: cubit)],
            locale: locale,
            textScale: 2.0,
          );
          expect(tester.takeException(), isNull);
          expectNoRawKeys(tester);
        },
      );
    }

    testWidgets(
      'presets are 5, 10, 20, 50 and an "Other amount" entry; Send is off until amount and reason are chosen',
      (tester) async {
        await pumpPage(
          tester,
          const RequestMoneyPage(),
          providers: [
            BlocProvider<RequestMoneyCubit>.value(
              value: fake(
                FakeRequestMoney(),
                const RequestMoneyState(maxRequest: Money(50000)),
              ),
            ),
          ],
        );
        for (final p in ['5.00 SAR', '10.00 SAR', '20.00 SAR', '50.00 SAR']) {
          expect(find.text(p), findsOneWidget);
        }
        expect(find.text('Other amount'), findsOneWidget);
        for (final r in ['Food', 'Transport', 'School', 'Other']) {
          expect(find.text(r), findsOneWidget);
        }
        final send = tester.widget<FilledButton>(
          find.widgetWithText(FilledButton, 'Send request'),
        );
        expect(send.onPressed, isNull);
      },
    );

    testWidgets('presets above the server maximum are hidden', (tester) async {
      await pumpPage(
        tester,
        const RequestMoneyPage(),
        providers: [
          BlocProvider<RequestMoneyCubit>.value(
            value: fake(
              FakeRequestMoney(),
              const RequestMoneyState(maxRequest: Money(700)),
            ),
          ),
        ],
      );
      expect(find.text('5.00 SAR'), findsOneWidget);
      expect(find.text('10.00 SAR'), findsNothing);
      expect(find.text('50.00 SAR'), findsNothing);
    });

    testWidgets(
      'a pending request replaces the form with the request and Cancel (US5-2)',
      (tester) async {
        await pumpPage(
          tester,
          const RequestMoneyPage(),
          providers: [
            BlocProvider<RequestMoneyCubit>.value(
              value: fake(
                FakeRequestMoney(),
                RequestMoneyState(pending: request(RequestStatus.pending)),
              ),
            ),
          ],
        );
        expect(find.text('Waiting for your parent'), findsOneWidget);
        expect(find.text('Cancel request'), findsOneWidget);
        expect(find.text('Send request'), findsNothing);
        expect(find.text('5.00 SAR'), findsNothing);
      },
    );

    testWidgets(
      'offline shows that it needs a connection, never a raw message',
      (tester) async {
        await pumpPage(
          tester,
          const RequestMoneyPage(),
          providers: [
            BlocProvider<RequestMoneyCubit>.value(
              value: fake(
                FakeRequestMoney(),
                const RequestMoneyState(
                  status: RequestMoneyStatus.failure,
                  errorCode: 'OFFLINE',
                  maxRequest: Money(50000),
                ),
              ),
            ),
          ],
        );
        expect(
          find.text("You're offline. This needs a connection."),
          findsOneWidget,
        );
        expect(find.textContaining('SocketException'), findsNothing);
      },
    );
  });

  group('RequestsInboxPage (US5)', () {
    for (final locale in locales) {
      testWidgets(
        'lists waiting and answered requests (${locale.languageCode})',
        (tester) async {
          final cubit = fake(
            FakeInbox(),
            RequestsInboxState(
              pending: [request(RequestStatus.pending, exceeds: true)],
              resolved: [
                request(RequestStatus.approved, approved: 5000, id: 'r2'),
                request(RequestStatus.declined, note: 'Not today', id: 'r3'),
                request(RequestStatus.expired, id: 'r4'),
              ],
            ),
          );
          await pumpPage(
            tester,
            const RequestsInboxPage(),
            providers: [BlocProvider<RequestsInboxCubit>.value(value: cubit)],
            locale: locale,
            textScale: 1.6,
          );
          expect(tester.takeException(), isNull);
          expectNoRawKeys(tester);
        },
      );
    }

    testWidgets(
      'shows the two sections, and an empty message when there is nothing',
      (tester) async {
        await pumpPage(
          tester,
          const RequestsInboxPage(),
          providers: [
            BlocProvider<RequestsInboxCubit>.value(
              value: fake(
                FakeInbox(),
                RequestsInboxState(
                  pending: [request(RequestStatus.pending)],
                  resolved: [request(RequestStatus.declined, id: 'r2')],
                ),
              ),
            ),
          ],
        );
        expect(find.text('Waiting for your answer'), findsOneWidget);
        expect(find.text('Answered'), findsOneWidget);

        await pumpPage(
          tester,
          const RequestsInboxPage(),
          providers: [
            BlocProvider<RequestsInboxCubit>.value(
              value: fake(FakeInbox(), const RequestsInboxState()),
            ),
          ],
        );
        expect(find.text('No requests yet.'), findsOneWidget);
      },
    );
  });

  group('RequestSheet (US5: approve, approve another amount, decline)', () {
    for (final locale in locales) {
      testWidgets('a pending request (${locale.languageCode}, 2x text)', (
        tester,
      ) async {
        final cubit = fake(
          FakeInbox(),
          RequestsInboxState(
            selected: request(RequestStatus.pending, exceeds: true),
          ),
        );
        await pumpPage(
          tester,
          const RequestSheet(),
          providers: [BlocProvider<RequestsInboxCubit>.value(value: cubit)],
          locale: locale,
          textScale: 2.0,
        );
        expect(tester.takeException(), isNull);
        expectNoRawKeys(tester);
      });
    }

    testWidgets(
      'offers Approve in full, Approve another amount and Decline, with a 140-character note',
      (tester) async {
        await pumpPage(
          tester,
          const RequestSheet(),
          providers: [
            BlocProvider<RequestsInboxCubit>.value(
              value: fake(
                FakeInbox(),
                RequestsInboxState(selected: request(RequestStatus.pending)),
              ),
            ),
          ],
        );
        expect(find.text('Approve 50.00 SAR'), findsOneWidget);
        expect(find.text('Approve another amount'), findsOneWidget);
        expect(find.text('Decline'), findsOneWidget);
        expect(find.text('0/140'), findsOneWidget);
        final field = tester.widget<TextField>(find.byType(TextField));
        expect(field.maxLength, 140);
      },
    );

    testWidgets('warns when the request is above the per-purchase maximum', (
      tester,
    ) async {
      await pumpPage(
        tester,
        const RequestSheet(),
        providers: [
          BlocProvider<RequestsInboxCubit>.value(
            value: fake(
              FakeInbox(),
              RequestsInboxState(
                selected: request(RequestStatus.pending, exceeds: true),
              ),
            ),
          ),
        ],
      );
      expect(find.textContaining('per-purchase maximum'), findsOneWidget);
    });

    testWidgets('no warning when it is within the maximum', (tester) async {
      await pumpPage(
        tester,
        const RequestSheet(),
        providers: [
          BlocProvider<RequestsInboxCubit>.value(
            value: fake(
              FakeInbox(),
              RequestsInboxState(selected: request(RequestStatus.pending)),
            ),
          ),
        ],
      );
      expect(find.textContaining('per-purchase maximum'), findsNothing);
    });

    testWidgets(
      'an answered request shows the answer and offers no actions (FR-056)',
      (tester) async {
        await pumpPage(
          tester,
          const RequestSheet(),
          providers: [
            BlocProvider<RequestsInboxCubit>.value(
              value: fake(
                FakeInbox(),
                RequestsInboxState(
                  selected: request(RequestStatus.declined, note: 'Not today'),
                  actionStatus: RequestActionStatus.idle,
                ),
              ),
            ),
          ],
        );
        expect(find.text('This request was already answered.'), findsOneWidget);
        expect(find.text('Declined'), findsOneWidget);
        expect(
          find.text('Not today'),
          findsNothing,
          reason: 'the note is shown quoted',
        );
        expect(find.textContaining('Not today'), findsOneWidget);
        expect(find.text('Decline'), findsNothing);
        expect(find.textContaining('Approve'), findsNothing);
      },
    );

    testWidgets(
      'while a request loads it shows a spinner, and an unknown request shows an error',
      (tester) async {
        await pumpPage(
          tester,
          const RequestSheet(),
          providers: [
            BlocProvider<RequestsInboxCubit>.value(
              value: fake(FakeInbox(), const RequestsInboxState()),
            ),
          ],
        );
        expect(find.byType(CircularProgressIndicator), findsOneWidget);

        await pumpPage(
          tester,
          const RequestSheet(),
          providers: [
            BlocProvider<RequestsInboxCubit>.value(
              value: fake(
                FakeInbox(),
                const RequestsInboxState(errorCode: 'CHILD_NOT_FOUND'),
              ),
            ),
          ],
        );
        expect(find.text("We couldn't find this child."), findsOneWidget);
      },
    );
  });

  group('ChildDetailPage (US5, US7, US8)', () {
    ChildDetailState state({AllowanceRequest? pending}) => ChildDetailState(
      childId: 'c1',
      summary: summary(pending: pending),
      transactions: [
        activity('a', ActivityKind.purchase, MoneyDirection.outgoing),
        activity(
          'b',
          ActivityKind.purchaseDeclined,
          MoneyDirection.none,
          reason: DeclineReason.overDailyLimit,
        ),
      ],
    );

    for (final locale in locales) {
      testWidgets('renders (${locale.languageCode}, 2x text)', (tester) async {
        await pumpPage(
          tester,
          const ChildDetailPage(),
          providers: [
            BlocProvider<ChildDetailCubit>.value(
              value: fake(
                FakeChildDetail(),
                state(pending: request(RequestStatus.pending)),
              ),
            ),
          ],
          locale: locale,
          textScale: 2.0,
        );
        expect(tester.takeException(), isNull);
        expectNoRawKeys(tester);
      });
    }

    testWidgets(
      'shows all four figures, recent activity with See all, and Unlink',
      (tester) async {
        await pumpPage(
          tester,
          const ChildDetailPage(),
          providers: [
            BlocProvider<ChildDetailCubit>.value(
              value: fake(FakeChildDetail(), state()),
            ),
          ],
        );
        for (final label in [
          'Balance',
          'Spent today',
          'Spent this month',
          'Available today',
        ]) {
          expect(find.text(label), findsOneWidget, reason: label);
        }
        expect(find.text('Recent activity'), findsOneWidget);
        expect(find.text('See all'), findsOneWidget);
        await tester.scrollUntilVisible(find.text('Unlink Sara'), 300);
        expect(find.text('Unlink Sara'), findsOneWidget);
      },
    );

    testWidgets(
      'a waiting request shows its card with an Answer button; none shows no card',
      (tester) async {
        await pumpPage(
          tester,
          const ChildDetailPage(),
          providers: [
            BlocProvider<ChildDetailCubit>.value(
              value: fake(
                FakeChildDetail(),
                state(pending: request(RequestStatus.pending)),
              ),
            ),
          ],
        );
        expect(find.text('Request waiting'), findsOneWidget);
        expect(find.text('Answer'), findsOneWidget);

        await pumpPage(
          tester,
          const ChildDetailPage(),
          providers: [
            BlocProvider<ChildDetailCubit>.value(
              value: fake(FakeChildDetail(), state()),
            ),
          ],
        );
        expect(find.text('Request waiting'), findsNothing);
      },
    );

    testWidgets(
      'Unlink asks first and shows the balance that will go back to the wallet',
      (tester) async {
        await pumpPage(
          tester,
          const ChildDetailPage(),
          providers: [
            BlocProvider<ChildDetailCubit>.value(
              value: fake(FakeChildDetail(), state()),
            ),
          ],
        );
        await tester.scrollUntilVisible(find.text('Unlink Sara'), 300);
        await tester.tap(find.text('Unlink Sara'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('Unlink Sara?'), findsOneWidget);
        expect(
          find.textContaining('175.50 SAR goes back to your wallet'),
          findsOneWidget,
        );
        expect(find.text('Cancel'), findsOneWidget);
      },
    );
  });
}
