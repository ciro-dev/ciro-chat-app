import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/features/auth/presentation/bloc/auth_cubit.dart';
import 'package:ciro_chat_app/features/auth/presentation/pages/mobile_number_screen.dart';
import 'package:ciro_chat_app/features/auth/presentation/pages/verify_code_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../family_allowance/presentation/ui_test_helpers.dart';

class _MockAuthCubit extends MockCubit<AuthState> implements AuthCubit {}

/// The number screen stays under the code screen, so both hear the refusal.
void main() {
  setUpAll(initUiTests);

  for (final locale in kLocales) {
    for (final (name, page) in <(String, Widget)>[
      ('code', const VerifyCodeScreen(phoneNumber: '+966500000000')),
      ('number', const MobileNumberScreen()),
    ]) {
      testWidgets('$name screen says how long to wait ($locale)', (
        tester,
      ) async {
        final cubit = _MockAuthCubit();
        whenListen(
          cubit,
          Stream<AuthState>.value(
            const AuthError(
              ServerFailure('There was an Error', statusCode: 429),
            ),
          ),
          initialState: const Unauthenticated(),
        );
        await pumpUi(
          tester,
          ScreenUtilInit(
            designSize: const Size(375, 812),
            builder: (_, _) => page,
          ),
          providers: [BlocProvider<AuthCubit>.value(value: cubit)],
          locale: locale,
          // The square letters of the test font need more room than real ones.
          width: 800,
        );
        await tester.pump();
        expect(find.text(tr(locale, 'auth_too_many_attempts')), findsOneWidget);
        expect(find.textContaining('There was an Error'), findsNothing);
        await tester.pump(const Duration(seconds: 5));
        await tester.pump(const Duration(seconds: 1));
      });
    }
  }
}
