import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/error/failures.dart';
import '../../domain/entities/privacy_settings.dart';
import '../../domain/repositories/profile_repository.dart';

class PrivacyState extends Equatable {
  const PrivacyState({this.settings, this.failure});

  /// `null` until the server answered once.
  final PrivacySettings? settings;

  /// Why the last load failed.
  final Failure? failure;

  @override
  List<Object?> get props => [settings, failure];
}

@injectable
class PrivacyCubit extends Cubit<PrivacyState> {
  PrivacyCubit(this._repository) : super(const PrivacyState());

  final ProfileRepository _repository;

  Future<void> load() async {
    emit(PrivacyState(settings: state.settings));
    final result = await _repository.fetchPrivacy();
    if (isClosed) return;
    emit(
      result.fold(
        (failure) => PrivacyState(settings: state.settings, failure: failure),
        (settings) => PrivacyState(settings: settings),
      ),
    );
  }

  /// Shows [value] at once and puts the old one back when the server refuses.
  /// Returns the failure, or `null` when it was saved.
  Future<Failure?> change(PrivacyField field, PrivacyAudience value) async {
    final before = state.settings;
    if (before == null || before.of(field) == value) return null;
    emit(PrivacyState(settings: before.withValue(field, value)));
    final result = await _repository.updatePrivacy(field, value);
    if (isClosed) return null;
    return result.fold((failure) {
      // Only this field, and only if it was not changed again meanwhile.
      final now = state.settings;
      if (now != null && now.of(field) == value) {
        emit(PrivacyState(settings: now.withValue(field, before.of(field))));
      }
      return failure;
    }, (_) => null);
  }
}
