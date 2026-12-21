import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/activity_item.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/child_summary.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/family_role.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/money.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/simulation.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/bloc/allowance_simulator_cubit.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/pages/dev/allowance_simulator_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import '../ui_test_helpers.dart';

class FakeSimulator extends MockCubit<AllowanceSimulatorState>
    implements AllowanceSimulatorCubit {}

/// Dev-only screen (FR-060): checked only for rendering in both languages at 2x
/// text and for showing localized text, never a raw backend message.
void main() {
  setUpAll(initUiTests);

  final children = [
    ChildListItem(
      childId: 'c1',
      name: 'Sara',
      rev: 1,
      balance: const Money(17550),
      spentToday: const Money(2500),
      cardStatus: CardStatus.active,
      hasPendingRequest: false,
    ),
    ChildListItem(
      childId: 'c2',
      name: 'Mohammed Al-Otaibi',
      rev: 1,
      balance: const Money(0),
      spentToday: const Money(0),
      cardStatus: CardStatus.paused,
      hasPendingRequest: false,
    ),
  ];

  final results = [
    const SimulatorResult(
      id: 1,
      kind: SimulatorResultKind.purchase,
      label: 'School canteen',
      amount: Money(2500),
      approved: true,
      balance: Money(15050),
      spentToday: Money(5000),
      availableToday: Money(0),
    ),
    const SimulatorResult(
      id: 2,
      kind: SimulatorResultKind.purchase,
      label: 'Toy Store',
      amount: Money(3001),
      approved: false,
      declineReason: DeclineReason.overPerPurchaseLimit,
    ),
    const SimulatorResult(
      id: 3,
      kind: SimulatorResultKind.refund,
      label: 'School canteen',
      amount: Money(2500),
      creditedTo: RefundRecipient.child,
    ),
    const SimulatorResult(
      id: 4,
      kind: SimulatorResultKind.topUp,
      amount: Money(10000),
      balance: Money(50000),
    ),
    const SimulatorResult(
      id: 5,
      kind: SimulatorResultKind.job,
      job: 'payouts',
      processed: 3,
    ),
    const SimulatorResult(
      id: 6,
      kind: SimulatorResultKind.purchase,
      label: 'Cafe',
      amount: Money(100),
      errorCode: 'LEDGER_UNAVAILABLE',
    ),
  ];

  final states = <String, AllowanceSimulatorState>{
    'a child (own card)': const AllowanceSimulatorState(role: FamilyRole.child),
    'a parent with children and a target selected, with results':
        AllowanceSimulatorState(
          role: FamilyRole.parent,
          children: children,
          selectedChildId: 'c1',
          results: results,
          purchases: const [
            SimulatedPurchaseRecord(
              transactionId: 't1',
              merchantName: 'School canteen',
              amount: Money(2500),
              remaining: Money(2500),
            ),
          ],
        ),
    'busy with an input error': const AllowanceSimulatorState(
      role: FamilyRole.child,
      busy: true,
      errorCode: 'amount',
    ),
    'no child chosen': AllowanceSimulatorState(
      role: FamilyRole.parent,
      children: children,
      errorCode: 'noChild',
    ),
  };

  for (final locale in kLocales) {
    for (final entry in states.entries) {
      testWidgets(
        '${entry.key} renders in ${locale.languageCode} at 2x text without overflow',
        (tester) async {
          await pumpUi(
            tester,
            const AllowanceSimulatorPage(),
            providers: [
              BlocProvider<AllowanceSimulatorCubit>.value(
                value: stub(FakeSimulator(), entry.value),
              ),
            ],
            locale: locale,
            textScale: 2.0,
            height: 2000,
          );
          expectHealthyScreen(tester, locale);
          // The lower sections (results, refunds, jobs) are built lazily: scroll through them too.
          for (var i = 0; i < 6; i++) {
            await tester.drag(
              find.byType(ListView).first,
              const Offset(0, -700),
            );
            await tester.pump();
          }
          expectNoOverflow(tester);
          expectNoRawKeys(tester);
        },
      );
    }
  }

  testWidgets('a backend error is shown as localized text only', (
    tester,
  ) async {
    await pumpUi(
      tester,
      const AllowanceSimulatorPage(),
      providers: [
        BlocProvider<AllowanceSimulatorCubit>.value(
          value: stub(
            FakeSimulator(),
            const AllowanceSimulatorState(
              role: FamilyRole.child,
              errorCode: 'SOME_UNKNOWN_CODE',
            ),
          ),
        ),
      ],
    );
    expect(
      find.text(tr(const Locale('en'), 'allowance.errors.generic')),
      findsOneWidget,
    );
    expect(find.textContaining('SOME_UNKNOWN_CODE'), findsNothing);
  });
}
