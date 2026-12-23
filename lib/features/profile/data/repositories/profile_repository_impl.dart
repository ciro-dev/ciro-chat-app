import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:fpdart/fpdart.dart';
import 'package:injectable/injectable.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/error/failures.dart';
import '../../../auth/data/datasources/auth_local_data_source.dart';
import '../../domain/entities/notification_settings.dart';
import '../../domain/entities/privacy_settings.dart';
import '../../domain/entities/public_profile.dart';
import '../../domain/entities/user_profile.dart';
import '../../domain/repositories/profile_repository.dart';
import '../datasources/profile_remote_data_source.dart';
import '../models/profile_settings_models.dart';
import '../models/public_profile_model.dart';
import '../models/user_profile_model.dart';

@LazySingleton(as: ProfileRepository)
class ProfileRepositoryImpl implements ProfileRepository {
  ProfileRepositoryImpl(this._remote, this._authLocal);

  final ProfileRemoteDataSource _remote;
  final AuthLocalDataSource _authLocal;

  @visibleForTesting
  static const vibrateKey = 'notifications_vibrate';

  @override
  Future<UserProfile?> cachedProfile() async {
    try {
      final profile = UserProfileModel.tryDecode(
        await _authLocal.getUserProfile(),
      );
      if (profile == null) return null;
      return profile.id == await _authLocal.getUserId() ? profile : null;
    } catch (e) {
      debugPrint('[ProfileRepository] Reading the stored profile failed: $e');
      return null;
    }
  }

  @override
  Future<Either<Failure, UserProfile>> fetchProfile() =>
      _profile(_remote.getMe);

  @override
  Future<Either<Failure, UserProfile>> updateProfile({
    String? name,
    String? bio,
    String? email,
    String? avatarUrl,
    String? language,
  }) => _profile(
    () => _remote.updateMe({
      if (name != null) 'name': name,
      if (bio != null) 'bio': bio,
      if (email != null) 'email': email,
      if (avatarUrl != null) 'avatarUrl': avatarUrl,
      if (language != null) 'language': language,
    }),
  );

  @override
  Future<Either<Failure, UserProfile>> changeCiroId(String ciroId) =>
      _profile(() => _remote.changeCiroId(ciroId));

  @override
  Future<Either<Failure, UserProfile>> uploadAvatar(String filePath) =>
      _profile(() => _remote.uploadAvatar(filePath));

  @override
  Future<Either<Failure, PublicProfile>> findByProfileLink(
    String ciroId,
    String code,
  ) => _guard(
    () async => PublicProfileModel.fromJson(
      await _remote.findByProfileLink(ciroId, code),
    ),
  );

  @override
  Future<Either<Failure, PrivacySettings>> fetchPrivacy() => _guard(
    () async => PrivacySettingsModel.fromJson(await _remote.getPrivacy()),
  );

  @override
  Future<Either<Failure, PrivacySettings>> updatePrivacy(
    PrivacyField field,
    PrivacyAudience value,
  ) => _guard(
    () async => PrivacySettingsModel.fromJson(
      await _remote.updatePrivacy({field.name: value.name}),
    ),
  );

  @override
  Future<Either<Failure, NotificationSettings>> fetchNotificationSettings() =>
      _guard(
        () async => NotificationSettingsModel.fromJson(
          await _remote.getNotificationSettings(),
        ),
      );

  @override
  Future<Either<Failure, NotificationSettings>> updateNotificationSetting(
    NotificationSwitch key,
    bool value,
  ) => _guard(
    () async => NotificationSettingsModel.fromJson(
      await _remote.updateNotificationSettings({key.name: value}),
    ),
  );

  @override
  Future<bool> vibrateEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(vibrateKey) ?? true;
  }

  @override
  Future<void> setVibrateEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(vibrateKey, value);
  }

  Future<Either<Failure, UserProfile>> _profile(
    Future<Map<String, dynamic>> Function() request,
  ) => _guard(() async {
    final profile = UserProfileModel.fromJson(await request());
    await _store(profile);
    return profile;
  });

  /// Skipped when the response belongs to another account: a request that
  /// outlives a logout must not leave its profile behind for the next user.
  Future<void> _store(UserProfileModel profile) async {
    try {
      if (profile.id.isEmpty || profile.id != await _authLocal.getUserId()) {
        return;
      }
      await _authLocal.saveUserProfile(profile.encode());
    } catch (e) {
      debugPrint('[ProfileRepository] Storing the profile failed: $e');
    }
  }

  Future<Either<Failure, T>> _guard<T>(Future<T> Function() run) async {
    try {
      return Right(await run());
    } on DioException catch (e) {
      return Left(ServerFailure.fromDioException(e));
    } catch (e) {
      // The code keeps it apart from a connection problem, which has none.
      return Left(ServerFailure(e.toString(), code: 'UNREADABLE_RESPONSE'));
    }
  }
}
