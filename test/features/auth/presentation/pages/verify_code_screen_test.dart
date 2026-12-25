import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/core/routing/app_router.dart';
import 'package:ciro_chat_app/features/auth/presentation/bloc/auth_cubit.dart';
import 'package:ciro_chat_app/features/auth/presentation/pages/mobile_number_screen.dart';
import 'package:ciro_chat_app/features/auth/presentation/pages/verify_code_screen.dart';
import 'package:ciro_chat_app/features/auth/presentation/widgets/code_field.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';

import '../../../family_allowance/presentation/ui_test_helpers.dart';

class _AuthCubit extends MockCubit<AuthState> implements AuthCubit {}

/// Lets a test change the state by hand, as the real cubit does.
class _States extends Cubit<AuthState> {
  _States() : super(const Unauthenticated());
  void show(AuthState state) => emit(state);
}

void main() {
  setUpAll(initUiTests);

  const phone = '+201001234567';
  late _AuthCubit cubit;
  late _States states;

  setUp(() {
    states = _States();
    cubit = _AuthCubit();
    when(() => cubit.state).thenAnswer((_) => states.state);
    when(() => cubit.stream).thenAnswer((_) => states.stream);
    when(() => cubit.submitPhoneNumber(any())).thenAnswer((_) async {
      states
        ..show(const AuthLoading())
        ..show(const Unauthenticated());
    });
    when(() => cubit.submitOtp(any(), any())).thenAnswer((_) async {
      states
        ..show(const AuthLoading())
        ..show(
          const AuthError(
            ServerFailure('Invalid or expired OTP', statusCode: 401),
          ),
        );
    });
  });
  tearDown(() => states.close());

  Widget page(Widget child) => BlocProvider<AuthCubit>.value(
    value: cubit,
    child: ScreenUtilInit(
      designSize: const Size(375, 812),
      builder: (_, _) => child,
    ),
  );

  /// Types a number on the first page and goes on to the code page.
  Future<void> openCodePage(WidgetTester tester, Locale locale) async {
    await pumpUi(
      tester,
      page(const MobileNumberScreen()),
      locale: locale,
      width: 800,
      extraRoutes: {
        '${AppRouterName.auth}/${AppRouterName.verify}': (_) =>
            page(const VerifyCodeScreen(phoneNumber: phone)),
      },
    );
    await tester.enterText(find.byType(TextFormField), '1001234567');
    await tester.pump();
    await tester.tap(find.text(tr(locale, 'profile_change_phone_btn')));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(VerifyCodeScreen), findsOneWidget);
  }

  Future<void> waitForMessages(WidgetTester tester) async {
    await tester.pump(const Duration(seconds: 5));
    await tester.pump(const Duration(seconds: 1));
  }

  for (final locale in kLocales) {
    testWidgets('a wrong code is said once and can be typed again ($locale)', (
      tester,
    ) async {
      await openCodePage(tester, locale);
      await tester.enterText(
        find.descendant(
          of: find.byType(CodeField),
          matching: find.byType(EditableText),
        ),
        '000000',
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      final said = find.text(tr(locale, 'profile_verify_phone_invalid'));
      expect(said, findsOneWidget);
      expect(
        tester.widget<CodeField>(find.byType(CodeField)).controller.text,
        isEmpty,
      );
      await waitForMessages(tester);
      expect(said, findsNothing, reason: 'the page below must stay quiet');
      expectNoOverflow(tester);
    });

    testWidgets('a new code does not open a second code page ($locale)', (
      tester,
    ) async {
      await openCodePage(tester, locale);
      await tester.tap(find.text(tr(locale, 'profile_verify_phone_resend')));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      verify(() => cubit.submitPhoneNumber(any())).called(2);
      expect(
        find.text(tr(locale, 'profile_verify_phone_resent')),
        findsOneWidget,
      );
      expect(
        find.byType(VerifyCodeScreen, skipOffstage: false),
        findsOneWidget,
      );
      await waitForMessages(tester);
    });
  }
}
