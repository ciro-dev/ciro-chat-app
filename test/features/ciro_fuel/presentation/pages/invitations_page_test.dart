import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/person.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/invitations_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/driver/invitations_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../fake_drivers_repository.dart';
import '../fuel_ui_test_helpers.dart';

class _MockInvitations extends MockCubit<InvitationsState>
    implements InvitationsCubit {}

void main() {
  setUpAll(() {
    initUiTests();
    dotenv.loadFromString(envString: 'API_URL=http://localhost');
  });

  late _MockInvitations cubit;
  setUp(() {
    cubit = _MockInvitations();
    when(() => cubit.close()).thenAnswer((_) async {});
    when(() => cubit.accept(any())).thenAnswer((_) async {});
    when(() => cubit.reject(any())).thenAnswer((_) async {});
    when(() => cubit.refresh()).thenAnswer((_) async {});
  });

  Future<void> pump(
    WidgetTester tester,
    InvitationsState state, {
    Locale locale = const Locale('en'),
  }) async {
    stub(cubit, state);
    await pumpUi(
      tester,
      const InvitationsPage(),
      providers: [BlocProvider<InvitationsCubit>.value(value: cubit)],
      locale: locale,
      textScale: 2,
      height: 2000,
    );
  }

  final pending = invitation(
    counterpart: const Person(id: 'o1', name: 'Layla'),
  );

  for (final locale in kLocales) {
    testWidgets('pending card in ${locale.languageCode}', (tester) async {
      await pump(
        tester,
        InvitationsState(received: [pending], loaded: true),
        locale: locale,
      );
      expect(find.byKey(const ValueKey('accept-i1')), findsOneWidget);
      expect(find.byKey(const ValueKey('reject-i1')), findsOneWidget);
      expect(find.text('ABD1234'), findsOneWidget);
      expect(find.text('Toyota Camry'), findsOneWidget);
      expectNoRawFuelKeys(tester);
      expectNoOverflow(tester);
      expectDirection(tester, locale);
    });
  }

  testWidgets('the card names the owner', (tester) async {
    await pump(tester, InvitationsState(received: [pending], loaded: true));
    expect(find.textContaining('Layla'), findsWidgets);
  });

  testWidgets('Accept and Reject call the cubit', (tester) async {
    await pump(tester, InvitationsState(received: [pending], loaded: true));
    await tester.tap(find.byKey(const ValueKey('accept-i1')));
    verify(() => cubit.accept('i1')).called(1);
    await tester.tap(find.byKey(const ValueKey('reject-i1')));
    verify(() => cubit.reject('i1')).called(1);
  });

  testWidgets('while one is being answered both buttons are off', (
    tester,
  ) async {
    await pump(
      tester,
      InvitationsState(received: [pending], loaded: true, busyId: 'i1'),
    );
    expect(
      tester
          .widget<OutlinedButton>(find.byKey(const ValueKey('reject-i1')))
          .onPressed,
      isNull,
    );
  });

  testWidgets('answered invitations show a status and no buttons', (
    tester,
  ) async {
    await pump(
      tester,
      InvitationsState(
        received: [invitation(id: 'i2', status: InvitationStatus.accepted)],
        loaded: true,
      ),
    );
    expect(find.byKey(const ValueKey('accept-i2')), findsNothing);
    expect(find.byKey(const ValueKey('status-i2')), findsOneWidget);
  });

  testWidgets('empty list', (tester) async {
    await pump(tester, const InvitationsState(loaded: true));
    expect(find.byKey(const ValueKey('invitations-empty')), findsOneWidget);
  });

  testWidgets('an answer error shows', (tester) async {
    await pump(
      tester,
      InvitationsState(
        received: [pending],
        loaded: true,
        error: FuelErrorCode.inviteAnswered,
      ),
    );
    expect(
      find.text(tr(const Locale('en'), 'fuel.errors.inviteAnswered')),
      findsOneWidget,
    );
  });
}
