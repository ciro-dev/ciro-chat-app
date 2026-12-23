import 'package:easy_localization/easy_localization.dart';

import '../bloc/change_phone_cubit.dart';

String changePhoneErrorText(ChangePhoneError error) => switch (error) {
  ChangePhoneError.sameNumber => 'profile_change_phone_same',
  ChangePhoneError.numberInUse => 'profile_change_phone_in_use',
  ChangePhoneError.invalidCode => 'profile_verify_phone_invalid',
  ChangePhoneError.smsFailed => 'profile_change_phone_sms_failed',
  ChangePhoneError.tooManyAttempts => 'profile_error_too_many',
  ChangePhoneError.offline => 'profile_error_offline',
  ChangePhoneError.unknown => 'profile_error_generic',
}.tr();
