import 'package:easy_localization/easy_localization.dart';

import '../../../../core/error/failures.dart';

/// What the login screens say about [failure]. The server's own message is
/// never shown: it is English and written for developers.
String authErrorText(Failure failure) => _keyOf(failure).tr();

String _keyOf(Failure failure) {
  if (failure is! ServerFailure) return 'profile_error_generic';
  return switch (failure.statusCode) {
    400 when failure.code == 'SMS_COUNTRY_NOT_SUPPORTED' =>
      'auth_country_not_supported',
    401 => 'profile_verify_phone_invalid',
    403 when failure.code == 'ACCOUNT_BANNED' => 'auth_account_banned',
    // The server refuses a sixth login code for one phone number within 15
    // minutes, even the right one.
    429 => 'auth_too_many_attempts',
    503 => 'profile_change_phone_sms_failed',
    null when failure.code == null => 'profile_error_offline',
    _ => 'profile_error_generic',
  };
}
