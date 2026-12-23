import 'dart:io';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fpdart/fpdart.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/error/failures.dart';
import '../../domain/entities/user_profile.dart';
import '../../domain/repositories/profile_repository.dart';

class ProfileState extends Equatable {
  const ProfileState({
    this.profile,
    this.loading = false,
    this.saving = false,
    this.uploadingAvatar = false,
    this.loadFailure,
  });

  final UserProfile? profile;
  final bool loading;
  final bool saving;
  final bool uploadingAvatar;

  /// Why the last [ProfileCubit.load] failed; `null` after one that worked.
  final Failure? loadFailure;

  ProfileState copyWith({
    UserProfile? profile,
    bool? loading,
    bool? saving,
    bool? uploadingAvatar,
    Failure? loadFailure,
    bool clearLoadFailure = false,
  }) => ProfileState(
    profile: profile ?? this.profile,
    loading: loading ?? this.loading,
    saving: saving ?? this.saving,
    uploadingAvatar: uploadingAvatar ?? this.uploadingAvatar,
    loadFailure: clearLoadFailure ? null : (loadFailure ?? this.loadFailure),
  );

  @override
  List<Object?> get props => [
    profile,
    loading,
    saving,
    uploadingAvatar,
    loadFailure,
  ];
}

/// The chosen photo is larger than the server accepts. Found on the device,
/// before the upload starts.
class AvatarTooLargeFailure extends Failure {
  const AvatarTooLargeFailure() : super('Avatar larger than 5 MB');
}

/// The signed-in user's own profile, shared by every screen that shows it.
/// The writes return the failure, or `null` when they worked.
@lazySingleton
class ProfileCubit extends Cubit<ProfileState> {
  ProfileCubit(this._repository) : super(const ProfileState());

  static const maxAvatarBytes = 5 * 1024 * 1024;

  final ProfileRepository _repository;

  /// Goes up on [reset], so an answer that arrives after a logout is dropped.
  int _session = 0;

  /// Goes up on every successful write, so a [load] that started before the
  /// write can't put the old profile back.
  int _writes = 0;

  /// Shows the stored profile first, then the server's.
  Future<void> load() async {
    final session = _session;
    if (state.profile == null) {
      final cached = await _repository.cachedProfile();
      if (_isOver(session)) return;
      if (cached != null && state.profile == null) {
        emit(state.copyWith(profile: cached));
      }
    }

    final writes = _writes;
    emit(state.copyWith(loading: true));
    final result = await _repository.fetchProfile();
    if (_isOver(session)) return;
    result.fold(
      (failure) {
        debugPrint('[ProfileCubit] Load failed: ${failure.message}');
        emit(state.copyWith(loading: false, loadFailure: failure));
      },
      (profile) {
        emit(
          state.copyWith(
            loading: false,
            clearLoadFailure: true,
            profile: writes == _writes ? profile : null,
          ),
        );
      },
    );
  }

  /// Sends only the arguments that are not `null`.
  Future<Failure?> save({String? name, String? bio, String? email}) => _write(
    () => _repository.updateProfile(name: name, bio: bio, email: email),
    busy: (value) => state.copyWith(saving: value),
  );

  Future<Failure?> changeCiroId(String ciroId) => _write(
    () => _repository.changeCiroId(ciroId),
    busy: (value) => state.copyWith(saving: value),
  );

  Future<Failure?> uploadAvatar(String filePath) async {
    if (await File(filePath).length() > maxAvatarBytes) {
      return const AvatarTooLargeFailure();
    }
    return _write(
      () => _repository.uploadAvatar(filePath),
      busy: (value) => state.copyWith(uploadingAvatar: value),
    );
  }

  Future<Failure?> removeAvatar() => _write(
    () => _repository.updateProfile(avatarUrl: ''),
    busy: (value) => state.copyWith(uploadingAvatar: value),
  );

  /// Tells the server the app language. The app already switched, so a
  /// failure is only logged.
  Future<void> updateLanguage(String languageCode) async {
    final failure = await _write(
      () => _repository.updateProfile(language: languageCode),
    );
    if (failure != null) {
      debugPrint('[ProfileCubit] Language not sent: ${failure.message}');
    }
  }

  void reset() {
    _session++;
    emit(const ProfileState());
  }

  Future<Failure?> _write(
    Future<Either<Failure, UserProfile>> Function() request, {
    ProfileState Function(bool value)? busy,
  }) async {
    final session = _session;
    if (busy != null) emit(busy(true));
    final result = await request();
    if (_isOver(session)) return null;
    if (busy != null) emit(busy(false));
    return result.fold((failure) => failure, (profile) {
      _writes++;
      emit(state.copyWith(profile: profile));
      return null;
    });
  }

  bool _isOver(int session) => isClosed || session != _session;
}
