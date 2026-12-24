import 'package:easy_localization/easy_localization.dart';

import '../../../../core/error/failures.dart';

/// What the login screens say about [failure]. The server refuses a sixth
/// login code for one phone number within 15 minutes, even the right one.
String authErrorText(Failure failure) =>
    failure is ServerFailure && failure.statusCode == 429
    ? 'auth_too_many_attempts'.tr()
    : failure.message;
