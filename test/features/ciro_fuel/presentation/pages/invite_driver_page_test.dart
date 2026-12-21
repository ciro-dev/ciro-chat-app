import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/invite_driver_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/pages/cars/invite_driver_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../fuel_ui_test_helpers.dart';

class _MockInvite extends MockCubit<InviteDriverState>
    implements InviteDriverCubit {}

void main() {
  setUpAll(() {
    initUiTests();
    dotenv.loadFromString(envString: 'API_URL=http://localhost');
    registerFallbackValue(const InviteCandidate(userId: 'x', name: 'x'));
  });

  late _MockInvite cubit;
  setUp(() {
    cubit = _MockInvite();
    when(() => cubit.close()).thenAnswer((_) async {});
    when(() => cubit.invite(any())).thenAnswer((_) async {});
    when(() => cubit.search(any())).thenReturn(null);
    when(() => cubit.loadContacts()).thenAnswer((_) async {});
  });

  const sara = InviteCandidate(userId: 'd1', name: 'Sara', phone: '+201');
  const omar = InviteCandidate(userId: 'd2', name: 'Omar', phone: '+202');
  const me = InviteCandidate(userId: 'o1', name: 'Owner');

  Future<void> pump(
    WidgetTester tester,
    InviteDriverState state, {
    Locale locale = const Locale('en'),
  }) async {
    stub(cubit, state);
    await pumpUi(
      tester,
      const InviteDriverPage(),
      providers: [BlocProvider<InviteDriverCubit>.value(value: cubit)],
      locale: locale,
      textScale: 2,
    );
  }

  for (final locale in kLocales) {
    testWidgets('list in ${locale.languageCode}', (tester) async {
      await pump(
        tester,
        const InviteDriverState(contacts: [sara, omar], loading: false),
        locale: locale,
      );
      expect(find.byKey(const ValueKey('candidate-d1')), findsOneWidget);
      expect(find.byKey(const ValueKey('candidate-d2')), findsOneWidget);
      expectNoRawFuelKeys(tester);
      expectNoOverflow(tester);
      expectDirection(tester, locale);
    });
  }

  testWidgets('hidden picks are not listed', (tester) async {
    await pump(
      tester,
      const InviteDriverState(
        contacts: [sara, omar, me],
        loading: false,
        hiddenIds: {'o1', 'd1'},
      ),
    );
    expect(find.byKey(const ValueKey('candidate-d1')), findsNothing);
    expect(find.byKey(const ValueKey('candidate-o1')), findsNothing);
    expect(find.byKey(const ValueKey('candidate-d2')), findsOneWidget);
  });

  testWidgets('nobody left to invite says so', (tester) async {
    await pump(
      tester,
      const InviteDriverState(
        contacts: [sara],
        loading: false,
        hiddenIds: {'d1'},
      ),
    );
    expect(find.byKey(const ValueKey('invite-empty')), findsOneWidget);
  });

  testWidgets('Invite sends that contact', (tester) async {
    await pump(
      tester,
      const InviteDriverState(contacts: [sara], loading: false),
    );
    await tester.tap(find.byKey(const ValueKey('invite-d1')));
    verify(() => cubit.invite(sara)).called(1);
  });

  testWidgets('typing searches', (tester) async {
    await pump(
      tester,
      const InviteDriverState(contacts: [sara], loading: false),
    );
    await tester.enterText(find.byKey(const ValueKey('invite-search')), 'sa');
    verify(() => cubit.search('sa')).called(1);
  });

  testWidgets('the invite-exists message shows', (tester) async {
    await pump(
      tester,
      const InviteDriverState(
        contacts: [sara],
        loading: false,
        error: FuelErrorCode.inviteExists,
      ),
    );
    expect(
      find.text(tr(const Locale('en'), 'fuel.errors.inviteExists')),
      findsOneWidget,
    );
  });

  testWidgets('a refused permission asks for access and offers Retry', (
    tester,
  ) async {
    await pump(
      tester,
      const InviteDriverState(loading: false, contactsDenied: true),
    );
    expect(find.byKey(const ValueKey('contacts-problem')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('contacts-retry')));
    verify(() => cubit.loadContacts()).called(1);
  });
}
