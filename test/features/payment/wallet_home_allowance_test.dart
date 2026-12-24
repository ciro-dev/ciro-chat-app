import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/core/routing/app_router.dart';
import 'package:ciro_chat_app/core/theme/app_constants.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/child_summary.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/family_role.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/money.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/bloc/children_list_cubit.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/bloc/parent_wallet_cubit.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/widgets/child_tile.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/widgets/children_section.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/widgets/dev_tools_tap_target.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/widgets/parent_balance_card.dart';
import 'package:ciro_chat_app/features/payment/presentation/pages/wallet_home_screen.dart';
import 'package:ciro_chat_app/features/payment/presentation/widgets/wallet_quick_action_button.dart';
import 'package:ciro_chat_app/features/profile/domain/entities/user_profile.dart';
import 'package:ciro_chat_app/features/profile/presentation/bloc/profile_cubit.dart';
import 'package:ciro_chat_app/features/profile/presentation/widgets/profile_avatar.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

import '../family_allowance/presentation/ui_test_helpers.dart';

class FakeParentWallet extends MockCubit<ParentWalletState>
    implements ParentWalletCubit {}

class FakeProfile extends MockCubit<ProfileState> implements ProfileCubit {}

class FakeChildrenList extends MockCubit<ChildrenListState>
    implements ChildrenListCubit {}

/// 026: the parts of the wallet home this feature added (FR-026 real balance,
/// the children section, the hidden dev entry), and the screen showing only real
/// money and the signed-in user.
void main() {
  setUpAll(initUiTests);

  final wallet = ParentWallet(
    accountId: 'a1',
    balance: const Money(123456),
    syncedAt: DateTime.now(),
  );
  final kids = [
    ChildListItem(
      childId: 'c1',
      name: 'Sara',
      rev: 1,
      balance: const Money(17550),
      spentToday: const Money(2500),
      cardStatus: CardStatus.active,
      hasPendingRequest: true,
    ),
  ];

  Future<(FakeParentWallet, FakeChildrenList)> pumpHome(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
    double scale = 1.0,
    UserProfile? profile = const UserProfile(id: 'u1', name: 'Mona Adel'),
  }) async {
    final walletCubit = stub(
      FakeParentWallet(),
      ParentWalletState(wallet: wallet, loaded: true),
    );
    when(() => walletCubit.refresh()).thenAnswer((_) async {});
    final childrenCubit = stub(
      FakeChildrenList(),
      ChildrenListState(role: FamilyRole.parent, loaded: true, children: kids),
    );
    await pumpUi(
      tester,
      const WalletHomeScreen(),
      providers: [
        BlocProvider<ParentWalletCubit>.value(value: walletCubit),
        BlocProvider<ChildrenListCubit>.value(value: childrenCubit),
        BlocProvider<ProfileCubit>.value(
          value: stub(FakeProfile(), ProfileState(profile: profile)),
        ),
      ],
      locale: locale,
      textScale: scale,
      height: 2400,
      extraRoutes: {
        AppRouterName.fuelTopUp: (_) => const Scaffold(body: Text('top-up')),
      },
    );
    return (walletCubit, childrenCubit);
  }

  for (final locale in kLocales) {
    testWidgets(
      'shows the real balance and the children section (${locale.languageCode})',
      (tester) async {
        await pumpHome(tester, locale: locale);
        expectNoOverflow(tester);
        expectDirection(tester, locale);
        expect(find.byType(ParentBalanceCard), findsOneWidget);
        expect(
          find.text('1,234.56 ${tr(locale, 'allowance.currency')}'),
          findsOneWidget,
        );
        expect(find.byType(ChildrenSection), findsOneWidget);
        expect(find.byType(ChildTile), findsOneWidget);
        expect(find.text('Sara'), findsOneWidget);
        expect(
          find.text(tr(locale, 'allowance.children.title')),
          findsOneWidget,
        );
        expectNoRawKeys(tester);
      },
    );
  }

  for (final locale in kLocales) {
    testWidgets(
      'Add money opens the real top-up page (${locale.languageCode})',
      (tester) async {
        await pumpHome(tester, locale: locale);
        await tester.tap(find.text(tr(locale, 'wallet.addMoney')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('top-up'), findsOneWidget);
      },
    );

    testWidgets(
      'offers only Add money, with no sample people or transfers (${locale.languageCode})',
      (tester) async {
        await pumpHome(tester, locale: locale);
        expect(find.byType(WalletQuickActionButton), findsOneWidget);
        expect(find.byType(FloatingActionButton), findsNothing);
        for (final icon in [
          Icons.arrow_upward,
          Icons.arrow_downward,
          Icons.qr_code,
          Icons.document_scanner_outlined,
          Icons.notifications_none,
        ]) {
          expect(find.byIcon(icon), findsNothing);
        }
        expect(find.textContaining('Ahmed'), findsNothing);
        expectNoRawKeys(tester);
        expectNoOverflow(tester);
      },
    );
  }

  testWidgets('a tap on the balance card goes nowhere', (tester) async {
    await pumpHome(tester);
    await tester.tap(find.byType(ParentBalanceCard));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    expect(tester.takeException(), isNull);
    expect(find.byType(WalletHomeScreen), findsOneWidget);
    expect(
      GoRouter.of(tester.element(find.byType(WalletHomeScreen))).canPop(),
      isFalse,
    );
  });

  testWidgets('the header shows the signed-in user', (tester) async {
    await pumpHome(tester);
    expect(find.widgetWithText(ProfileAvatar, 'MA'), findsOneWidget);
  });

  testWidgets('the header invents no user before the profile loads', (
    tester,
  ) async {
    await pumpHome(tester, profile: null);
    expect(find.widgetWithIcon(ProfileAvatar, Icons.person), findsOneWidget);
  });

  testWidgets('the eye hides the real balance and shows it again', (
    tester,
  ) async {
    await pumpHome(tester);
    final amount = '1,234.56 ${tr(const Locale('en'), 'allowance.currency')}';
    expect(find.text(amount), findsOneWidget);
    await tester.tap(find.byIcon(Icons.visibility));
    await tester.pump();
    expect(find.text(amount), findsNothing);
    expect(find.text('****'), findsOneWidget);
    await tester.tap(find.byIcon(Icons.visibility_off));
    await tester.pump();
    expect(find.text(amount), findsOneWidget);
  });

  testWidgets('the balance is refreshed when the app comes back (FR-026)', (
    tester,
  ) async {
    final (walletCubit, _) = await pumpHome(tester);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    verify(() => walletCubit.refresh()).called(1);
  });

  testWidgets('the hidden simulator entry wraps the logo only in dev builds', (
    tester,
  ) async {
    await pumpHome(tester);
    final target = find.byType(DevToolsTapTarget);
    expect(target, findsOneWidget);
    final hasTapHandler = find
        .descendant(of: target, matching: find.byType(GestureDetector))
        .evaluate()
        .any((e) => (e.widget as GestureDetector).onTap != null);
    expect(
      hasTapHandler,
      AppConstants.kDevTools,
      reason: 'production builds must carry no hidden entry',
    );
  });

  for (final locale in kLocales) {
    testWidgets(
      'the parts this feature added do not overflow at 2x text (${locale.languageCode})',
      (tester) async {
        // Checks only the blocks this feature added, in the same screen width.
        final walletCubit = stub(
          FakeParentWallet(),
          ParentWalletState(wallet: wallet, loaded: true),
        );
        final childrenCubit = stub(
          FakeChildrenList(),
          ChildrenListState(
            role: FamilyRole.parent,
            loaded: true,
            children: kids,
          ),
        );
        await pumpUi(
          tester,
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                BlocBuilder<ParentWalletCubit, ParentWalletState>(
                  builder: (context, state) => ParentBalanceCard(
                    state: state,
                    visible: true,
                    onToggleVisibility: () {},
                  ),
                ),
                const SizedBox(height: 16),
                const ChildrenSection(),
              ],
            ),
          ),
          providers: [
            BlocProvider<ParentWalletCubit>.value(value: walletCubit),
            BlocProvider<ChildrenListCubit>.value(value: childrenCubit),
          ],
          scaffold: true,
          locale: locale,
          textScale: 2.0,
          height: 2400,
        );
        expectHealthyScreen(tester, locale);
      },
    );
  }
}
