import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/error/failures.dart';
import '../../domain/entities/notification_settings.dart';
import '../../domain/repositories/profile_repository.dart';

class NotificationSettingsState extends Equatable {
  const NotificationSettingsState({
    this.settings,
    this.vibrate = true,
    this.failure,
  });

  /// `null` until the server answered once.
  final NotificationSettings? settings;

  /// Kept on this device only.
  final bool vibrate;

  /// Why the last load failed.
  final Failure? failure;

  @override
  List<Object?> get props => [settings, vibrate, failure];
}

@injectable
class NotificationSettingsCubit extends Cubit<NotificationSettingsState> {
  NotificationSettingsCubit(this._repository)
    : super(const NotificationSettingsState());

  final ProfileRepository _repository;

  Future<void> load() async {
    final vibrate = await _repository.vibrateEnabled();
    if (isClosed) return;
    _emit(settings: state.settings, vibrate: vibrate);
    final result = await _repository.fetchNotificationSettings();
    if (isClosed) return;
    result.fold(
      (failure) => _emit(settings: state.settings, failure: failure),
      (settings) => _emit(settings: settings),
    );
  }

  /// Shows [value] at once and puts the old one back when the server refuses.
  /// Returns the failure, or `null` when it was saved.
  Future<Failure?> change(NotificationSwitch key, bool value) async {
    final before = state.settings;
    if (before == null || before.of(key) == value) return null;
    _emit(settings: before.withValue(key, value));
    final result = await _repository.updateNotificationSetting(key, value);
    if (isClosed) return null;
    return result.fold((failure) {
      // Only this switch, and only if it was not flipped again meanwhile.
      final now = state.settings;
      if (now != null && now.of(key) == value) {
        _emit(settings: now.withValue(key, before.of(key)));
      }
      return failure;
    }, (_) => null);
  }

  Future<void> setVibrate(bool value) async {
    _emit(settings: state.settings, vibrate: value, failure: state.failure);
    await _repository.setVibrateEnabled(value);
  }

  void _emit({
    required NotificationSettings? settings,
    bool? vibrate,
    Failure? failure,
  }) => emit(
    NotificationSettingsState(
      settings: settings,
      vibrate: vibrate ?? state.vibrate,
      failure: failure,
    ),
  );
}
