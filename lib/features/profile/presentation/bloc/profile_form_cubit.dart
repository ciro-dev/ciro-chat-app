import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/error/failures.dart';
import '../../domain/rules/ciro_id.dart';
import 'profile_cubit.dart';

enum CiroIdError { missing, invalid, taken, tooSoon }

enum EmailError { missing, invalid }

class ProfileFormState extends Equatable {
  const ProfileFormState({
    this.saving = false,
    this.saved = false,
    this.nameMissing = false,
    this.ciroIdError,
    this.nextCiroIdChange,
    this.emailError,
    this.failure,
  });

  final bool saving;

  /// Everything is on the server, or there was nothing to send.
  final bool saved;

  final bool nameMissing;
  final CiroIdError? ciroIdError;

  /// With [CiroIdError.tooSoon]: when the next change is allowed (UTC).
  final DateTime? nextCiroIdChange;
  final EmailError? emailError;

  /// A failure that belongs to no field.
  final Failure? failure;

  bool get _hasFieldError =>
      nameMissing || ciroIdError != null || emailError != null;

  @override
  List<Object?> get props => [
    saving,
    saved,
    nameMissing,
    ciroIdError,
    nextCiroIdChange,
    emailError,
    failure,
  ];
}

/// Checks the Profile Info form and sends only what the user changed.
@injectable
class ProfileFormCubit extends Cubit<ProfileFormState> {
  ProfileFormCubit(this._profile) : super(const ProfileFormState());

  final ProfileCubit _profile;

  static final _email = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

  Future<void> submit({
    required String name,
    required String bio,
    required String ciroId,
    required String email,
  }) async {
    if (state.saving) return;
    final current = _profile.state.profile;
    if (current == null) {
      // The profile never loaded, so the fields were not editable. A user who
      // just signed in must still be able to go on.
      emit(const ProfileFormState(saved: true));
      return;
    }

    final newName = _changed(name, current.chosenName);
    final newBio = _changed(bio, current.bio);
    final newCiroId = _changed(ciroId.toLowerCase(), current.ciroId);
    final newEmail = _changed(email, current.email);

    final checked = ProfileFormState(
      nameMissing: newName == '',
      ciroIdError: switch (newCiroId) {
        null => null,
        '' => CiroIdError.missing,
        final id => isValidCiroId(id) ? null : CiroIdError.invalid,
      },
      emailError: switch (newEmail) {
        null => null,
        '' => EmailError.missing,
        final value => _email.hasMatch(value) ? null : EmailError.invalid,
      },
    );
    if (checked._hasFieldError) {
      emit(checked);
      return;
    }

    emit(const ProfileFormState(saving: true));
    // First, because the server refuses it most often: nothing else is saved
    // yet when it does.
    if (newCiroId != null) {
      final failure = await _profile.changeCiroId(newCiroId);
      if (isClosed) return;
      if (failure != null) {
        emit(_ciroIdRefused(failure));
        return;
      }
    }
    if (newName != null || newBio != null || newEmail != null) {
      final failure = await _profile.save(
        name: newName,
        bio: newBio,
        email: newEmail,
      );
      if (isClosed) return;
      if (failure != null) {
        emit(ProfileFormState(failure: failure));
        return;
      }
    }
    emit(const ProfileFormState(saved: true));
  }

  /// The user is typing again, so the old messages no longer apply.
  void clearErrors() {
    if (!state.saving && state._hasFieldError) emit(const ProfileFormState());
  }

  /// [text] trimmed, or `null` when it still says what the server has.
  static String? _changed(String text, String original) {
    final value = text.trim();
    return text == original || value == original ? null : value;
  }

  static ProfileFormState _ciroIdRefused(Failure failure) {
    final code = failure is ServerFailure ? failure.code : null;
    return switch (code) {
      'CIRO_ID_TAKEN' => const ProfileFormState(ciroIdError: CiroIdError.taken),
      'CIRO_ID_CHANGE_TOO_SOON' => ProfileFormState(
        ciroIdError: CiroIdError.tooSoon,
        nextCiroIdChange: DateTime.tryParse(
          '${(failure as ServerFailure).data?['nextChangeAt']}',
        ),
      ),
      _ => ProfileFormState(failure: failure),
    };
  }
}
