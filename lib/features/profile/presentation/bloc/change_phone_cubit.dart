import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/services/push_notification_service.dart';
import '../../../auth/domain/repositories/auth_repository.dart';
import '../../../auth/presentation/bloc/auth_cubit.dart';

enum ChangePhoneStatus { idle, sending, codeSent, verifying, changed, failed }

enum ChangePhoneError {
  sameNumber,
  numberInUse,
  invalidCode,
  smsFailed,
  tooManyAttempts,
  offline,
  unknown,
}

class ChangePhoneState extends Equatable {
  const ChangePhoneState({this.status = ChangePhoneStatus.idle, this.error});

  final ChangePhoneStatus status;

  /// Set only when [status] is [ChangePhoneStatus.failed].
  final ChangePhoneError? error;

  bool get busy =>
      status == ChangePhoneStatus.sending ||
      status == ChangePhoneStatus.verifying;

  @override
  List<Object?> get props => [status, error];
}

/// Moves the account to a new phone number: sends the code, then verifies it.
///
/// It keeps its own state instead of using [AuthCubit]'s: the router sends the
/// user to the login screen on `AuthError`, and a wrong code here must not.
@injectable
class ChangePhoneCubit extends Cubit<ChangePhoneState> {
  ChangePhoneCubit(this._repository, this._authCubit, this._push)
    : super(const ChangePhoneState());

  final AuthRepository _repository;
  final AuthCubit _authCubit;
  final PushNotificationService _push;

  Future<void> sendCode(String newPhoneNumber) async {
    if (state.busy) return;
    emit(const ChangePhoneState(status: ChangePhoneStatus.sending));
    final result = await _repository.sendPhoneChangeOtp(newPhoneNumber);
    if (isClosed) return;
    emit(
      result.fold(
        (failure) => _failed(failure, sending: true),
        (_) => const ChangePhoneState(status: ChangePhoneStatus.codeSent),
      ),
    );
  }

  Future<void> verify(String newPhoneNumber, String code) async {
    if (state.busy) return;
    emit(const ChangePhoneState(status: ChangePhoneStatus.verifying));
    final deviceToken = _push.registeredDeviceToken;
    final result = await _repository.verifyPhoneChange(
      newPhoneNumber: newPhoneNumber,
      code: code,
      deviceToken: deviceToken,
      voipToken: _push.registeredVoipToken,
    );
    await result.fold(
      (failure) async {
        if (!isClosed) emit(_failed(failure, sending: false));
      },
      (response) async {
        // Runs even if the screen was closed: the old session is over.
        await _authCubit.onPhoneChanged(
          response,
          pushTokenKept: deviceToken != null && deviceToken.isNotEmpty,
        );
        if (isClosed) return;
        emit(const ChangePhoneState(status: ChangePhoneStatus.changed));
      },
    );
  }

  ChangePhoneState _failed(Failure failure, {required bool sending}) =>
      ChangePhoneState(
        status: ChangePhoneStatus.failed,
        error: _errorOf(failure, sending: sending),
      );

  static ChangePhoneError _errorOf(Failure failure, {required bool sending}) {
    if (failure is! ServerFailure) return ChangePhoneError.unknown;
    return switch (failure.statusCode) {
      400 when failure.message == 'This is already your phone number' =>
        ChangePhoneError.sameNumber,
      400 when !sending && failure.message == 'Invalid or expired OTP' =>
        ChangePhoneError.invalidCode,
      409 => ChangePhoneError.numberInUse,
      429 => ChangePhoneError.tooManyAttempts,
      503 when sending => ChangePhoneError.smsFailed,
      null => ChangePhoneError.offline,
      _ => ChangePhoneError.unknown,
    };
  }
}
