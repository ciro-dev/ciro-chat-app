import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/features/auth/presentation/widgets/auth_error_text.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../family_allowance/presentation/ui_test_helpers.dart';

void main() {
  setUpAll(initUiTests);

  const failures = <(Failure, String)>[
    (
      ServerFailure(
        'Codes are not sent to phone numbers of this country',
        code: 'SMS_COUNTRY_NOT_SUPPORTED',
        statusCode: 400,
      ),
      'auth_country_not_supported',
    ),
    (
      ServerFailure('Invalid or expired OTP', statusCode: 401),
      'profile_verify_phone_invalid',
    ),
    (
      ServerFailure(
        'This account is closed because it broke the rules',
        code: 'ACCOUNT_BANNED',
        statusCode: 403,
      ),
      'auth_account_banned',
    ),
    (ServerFailure('x', statusCode: 429), 'auth_too_many_attempts'),
    (ServerFailure('x', statusCode: 503), 'profile_change_phone_sms_failed'),
    (ServerFailure('x', statusCode: 500), 'profile_error_generic'),
    (ServerFailure('No Internet Connection'), 'profile_error_offline'),
    (AuthFailure('Invalid token payload'), 'profile_error_generic'),
  ];

  for (final locale in kLocales) {
    testWidgets('every login error has a text of its own ($locale)', (
      tester,
    ) async {
      await pumpUi(
        tester,
        Builder(
          builder: (_) => Column(
            children: [
              for (final (failure, _) in failures) Text(authErrorText(failure)),
            ],
          ),
        ),
        locale: locale,
        scaffold: true,
      );
      expect(
        tester.widgetList<Text>(find.byType(Text)).map((text) => text.data),
        [for (final (_, key) in failures) tr(locale, key)],
      );
    });
  }
}
