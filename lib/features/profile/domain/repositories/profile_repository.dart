import 'package:fpdart/fpdart.dart';

import '../../../../core/error/failures.dart';
import '../entities/notification_settings.dart';
import '../entities/privacy_settings.dart';
import '../entities/public_profile.dart';
import '../entities/user_profile.dart';

abstract class ProfileRepository {
  /// The last profile the server sent for the signed-in user, or `null`.
  Future<UserProfile?> cachedProfile();

  Future<Either<Failure, UserProfile>> fetchProfile();

  /// Sends only the arguments that are not `null`. An empty [bio] or
  /// [avatarUrl] clears it.
  Future<Either<Failure, UserProfile>> updateProfile({
    String? name,
    String? bio,
    String? email,
    String? avatarUrl,
    String? language,
  });

  Future<Either<Failure, UserProfile>> changeCiroId(String ciroId);

  Future<Either<Failure, UserProfile>> uploadAvatar(String filePath);

  /// The user of a profile link. Fails with a 404 when there is none, or when
  /// the link is no longer valid.
  Future<Either<Failure, PublicProfile>> findByProfileLink(
    String ciroId,
    String code,
  );

  Future<Either<Failure, PrivacySettings>> fetchPrivacy();

  Future<Either<Failure, PrivacySettings>> updatePrivacy(
    PrivacyField field,
    PrivacyAudience value,
  );

  Future<Either<Failure, NotificationSettings>> fetchNotificationSettings();

  Future<Either<Failure, NotificationSettings>> updateNotificationSetting(
    NotificationSwitch key,
    bool value,
  );

  /// The Vibrate switch. It stays on this device.
  Future<bool> vibrateEnabled();

  Future<void> setVibrateEnabled(bool value);
}
