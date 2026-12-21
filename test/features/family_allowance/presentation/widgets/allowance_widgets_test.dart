import 'package:ciro_chat_app/features/family_allowance/data/models/activity_item_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/allowance_request_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/child_summary_model.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/activity_item.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/allowance_request.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/child_summary.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/money.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/widgets/activity_tile.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/widgets/allowance_figures_card.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/widgets/request_status_chip.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Renders the new US4/US5/US7 widgets in English and Arabic (RTL) at a large
/// text scale. Any layout overflow or missing translation shows up as a test
/// failure (Flutter reports overflow as an exception).
Future<void> pumpLocalized(
  WidgetTester tester,
  Widget child, {
  Locale locale = const Locale('en'),
  double textScale = 1.0,
  double width = 360,
}) async {
  tester.view.physicalSize = Size(width, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  await tester.runAsync(() async {
    await tester.pumpWidget(
      EasyLocalization(
        supportedLocales: const [Locale('en'), Locale('ar')],
        path: 'assets/translations',
        fallbackLocale: const Locale('en'),
        startLocale: locale,
        child: Builder(
          builder: (context) => MaterialApp(
            locale: context.locale,
            supportedLocales: context.supportedLocales,
            localizationsDelegates: context.localizationDelegates,
            builder: (context, app) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(textScale)),
              child: app!,
            ),
            home: Scaffold(
              body: SingleChildScrollView(
                child: Padding(padding: const EdgeInsets.all(16), child: child),
              ),
            ),
          ),
        ),
      ),
    );
    // Translations load from the asset bundle.
    await Future<void>.delayed(const Duration(milliseconds: 300));
  });
  await tester.pumpAndSettle();
}

AllowanceRequestModel request(
  RequestStatus status, {
  int? approved,
  String? note,
}) => AllowanceRequestModel(
  id: 'r1',
  childId: 'c1',
  childName: 'Sara',
  amount: const Money(5000),
  reason: RequestReason.food,
  source: RequestSource.watch,
  status: status,
  approvedAmount: approved == null ? null : Money(approved),
  parentNote: note,
  createdAt: DateTime.utc(2026, 11, 18, 9),
  expiresAt: DateTime.utc(2026, 11, 19, 9),
);

ActivityItemModel item({
  ActivityKind? kind = ActivityKind.purchase,
  MoneyDirection direction = MoneyDirection.outgoing,
  int halalas = 2500,
  String? merchant = 'School canteen',
  DeclineReason? reason,
  String? note,
}) => ActivityItemModel(
  id: 'a1',
  childId: 'c1',
  occurredAt: DateTime.utc(2026, 11, 18, 9, 12),
  kind: kind,
  direction: direction,
  amount: Money(halalas),
  merchantName: merchant,
  declineReason: reason,
  note: note,
);

ChildSummaryModel summary() => ChildSummaryModel(
  childId: 'c1',
  childName: 'Sara',
  rev: 1,
  balance: const Money(17550),
  spentToday: const Money(2500),
  effectiveDailyLimit: const Money(5000),
  availableToday: const Money(2500),
  spentThisMonth: const Money(12500),
  allowancePaidThisMonth: const Money(30000),
  leftThisMonth: const Money(17500),
  cardStatus: CardStatus.active,
  limits: AllowanceLimits.empty,
  nextDay: NextDay(
    startsAt: DateTime.utc(2026, 11, 18, 21),
    availableToday: const Money(5000),
  ),
  updatedAt: DateTime.utc(2026, 11, 18, 15),
);

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    TestWidgetsFlutterBinding.ensureInitialized();
    await EasyLocalization.ensureInitialized();
  });

  const locales = [Locale('en'), Locale('ar')];

  group('RequestStatusChip: all six statuses', () {
    for (final locale in locales) {
      for (final status in RequestStatus.values) {
        testWidgets(
          '${status.wireName} in ${locale.languageCode}, large text',
          (tester) async {
            await pumpLocalized(
              tester,
              RequestStatusChip(request: request(status)),
              locale: locale,
              textScale: 2.0,
            );
            expect(tester.takeException(), isNull);
            final label = tester.widget<Text>(
              find.byWidgetPredicate(
                (w) =>
                    w is Text &&
                    w.data != null &&
                    w.data!.contains(_statusLabel(locale, status)),
              ),
            );
            expect(label.data, isNotEmpty);
          },
        );
      }
    }

    testWidgets(
      'approved shows what was paid, partial shows the amount and the parent’s note',
      (tester) async {
        await pumpLocalized(
          tester,
          RequestStatusChip(
            request: request(
              RequestStatus.partiallyApproved,
              approved: 2000,
              note: 'Use it for lunch',
            ),
          ),
        );
        expect(find.textContaining('20.00'), findsOneWidget);
        expect(find.textContaining('Use it for lunch'), findsOneWidget);
        expect(find.textContaining('50.00'), findsNothing);
      },
    );

    testWidgets('pending shows the requested amount', (tester) async {
      await pumpLocalized(
        tester,
        RequestStatusChip(request: request(RequestStatus.pending)),
      );
      expect(find.textContaining('50.00'), findsOneWidget);
    });
  });

  group('ActivityTile', () {
    for (final locale in locales) {
      testWidgets(
        'a declined purchase shows the reason (${locale.languageCode}), large text, no overflow',
        (tester) async {
          await pumpLocalized(
            tester,
            ActivityTile(
              item: item(
                kind: ActivityKind.purchaseDeclined,
                direction: MoneyDirection.none,
                halalas: 3001,
                merchant:
                    'A very long merchant name that has to wrap or be cut off',
                reason: DeclineReason.overPerPurchaseLimit,
              ),
            ),
            locale: locale,
            textScale: 2.0,
          );
          expect(tester.takeException(), isNull);
          expect(
            find.text('allowance.declineReasons.OVER_PER_PURCHASE_LIMIT'),
            findsNothing,
            reason: 'the key must be translated, not shown raw',
          );
        },
      );
    }

    testWidgets(
      'money in is signed +, money out −, and a declined purchase has no sign',
      (tester) async {
        await pumpLocalized(
          tester,
          Column(
            children: [
              ActivityTile(
                item: item(
                  kind: ActivityKind.topUp,
                  direction: MoneyDirection.incoming,
                  halalas: 10000,
                  merchant: null,
                ),
              ),
              ActivityTile(item: item(halalas: 2500)),
              ActivityTile(
                item: item(
                  kind: ActivityKind.purchaseDeclined,
                  direction: MoneyDirection.none,
                  halalas: 3001,
                ),
              ),
            ],
          ),
        );
        expect(find.text('+100.00 SAR'), findsOneWidget);
        expect(find.text('−25.00 SAR'), findsOneWidget);
        expect(find.text('30.01 SAR'), findsOneWidget);
      },
    );

    testWidgets(
      'a purchase shows the merchant; a payout shows its kind; a parent’s note is quoted',
      (tester) async {
        await pumpLocalized(
          tester,
          Column(
            children: [
              ActivityTile(item: item()),
              ActivityTile(
                item: item(
                  kind: ActivityKind.allowancePayout,
                  direction: MoneyDirection.incoming,
                  merchant: null,
                ),
              ),
              ActivityTile(
                item: item(
                  kind: ActivityKind.requestApproved,
                  direction: MoneyDirection.incoming,
                  merchant: null,
                  note: 'Use it for lunch',
                ),
              ),
            ],
          ),
        );
        expect(find.text('School canteen'), findsOneWidget);
        expect(find.text('Allowance'), findsOneWidget);
        expect(find.text('“Use it for lunch”'), findsOneWidget);
      },
    );

    testWidgets(
      'an activity kind this app version does not know still renders',
      (tester) async {
        await pumpLocalized(
          tester,
          ActivityTile(item: item(kind: null, merchant: null)),
        );
        expect(tester.takeException(), isNull);
        expect(find.text('Activity'), findsOneWidget);
      },
    );

    testWidgets('every one of the 13 kinds renders in both languages', (
      tester,
    ) async {
      for (final locale in locales) {
        await pumpLocalized(
          tester,
          Column(
            children: [
              for (final k in ActivityKind.values)
                ActivityTile(
                  item: item(kind: k, merchant: 'Shop'),
                ),
            ],
          ),
          locale: locale,
          textScale: 1.5,
        );
        expect(tester.takeException(), isNull, reason: locale.languageCode);
        for (final k in ActivityKind.values) {
          expect(
            find.text('allowance.activityKinds.${k.wireName}'),
            findsNothing,
            reason: '${k.wireName} untranslated',
          );
        }
      }
    });
  });

  group(
    'AllowanceFiguresCard (SC-010: available today is the biggest thing)',
    () {
      for (final locale in locales) {
        testWidgets(
          'renders in ${locale.languageCode} at 2x text on a narrow screen without overflow',
          (tester) async {
            await pumpLocalized(
              tester,
              AllowanceFiguresCard(summary: summary()),
              locale: locale,
              textScale: 2.0,
              width: 320,
            );
            expect(tester.takeException(), isNull);
          },
        );
      }

      testWidgets(
        'shows available today largest, then what is left and the balance',
        (tester) async {
          await pumpLocalized(tester, AllowanceFiguresCard(summary: summary()));
          double sizeOf(String text) =>
              tester.widget<Text>(find.text(text)).style!.fontSize!;
          expect(sizeOf('25.00 SAR'), greaterThan(sizeOf('175.00 SAR')));
          expect(
            find.text('175.00 SAR'),
            findsNWidgets(1),
          ); // left this month (17,500) …
          expect(
            find.text('175.50 SAR'),
            findsOneWidget,
          ); // … and the balance (17,550)
          expect(find.text('Available today'), findsOneWidget);
          expect(find.text('Left this month'), findsOneWidget);
          expect(find.text('Balance'), findsOneWidget);
        },
      );

      testWidgets('shows when the day resets, in the device’s own time zone', (
        tester,
      ) async {
        await pumpLocalized(tester, AllowanceFiguresCard(summary: summary()));
        final expected = DateFormat.jm(
          'en',
        ).format(DateTime.utc(2026, 11, 18, 21).toLocal());
        expect(find.text('Resets at $expected'), findsOneWidget);
      });

      testWidgets('without a next-day projection there is no reset line', (
        tester,
      ) async {
        final noNext = ChildSummaryModel(
          childId: 'c1',
          childName: 'Sara',
          rev: 1,
          balance: Money.zero,
          spentToday: Money.zero,
          effectiveDailyLimit: Money.zero,
          availableToday: Money.zero,
          spentThisMonth: Money.zero,
          allowancePaidThisMonth: Money.zero,
          leftThisMonth: Money.zero,
          cardStatus: CardStatus.active,
          limits: AllowanceLimits.empty,
          updatedAt: DateTime.utc(2026),
        );
        await pumpLocalized(tester, AllowanceFiguresCard(summary: noNext));
        expect(find.textContaining('Resets at'), findsNothing);
      });
    },
  );
}

String _statusLabel(Locale locale, RequestStatus status) {
  const en = {
    RequestStatus.pending: 'Waiting for answer',
    RequestStatus.approved: 'Approved',
    RequestStatus.partiallyApproved: 'Partly approved',
    RequestStatus.declined: 'Declined',
    RequestStatus.expired: 'Expired',
    RequestStatus.cancelled: 'Cancelled',
  };
  const ar = {
    RequestStatus.pending: 'بانتظار الرد',
    RequestStatus.approved: 'تمت الموافقة',
    RequestStatus.partiallyApproved: 'تمت الموافقة جزئيًا',
    RequestStatus.declined: 'مرفوض',
    RequestStatus.expired: 'منتهي الصلاحية',
    RequestStatus.cancelled: 'ملغى',
  };
  return (locale.languageCode == 'ar' ? ar : en)[status]!;
}
