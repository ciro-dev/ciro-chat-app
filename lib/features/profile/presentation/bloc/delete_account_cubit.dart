import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/network/dio_client.dart'
    show globalOnUnauthorizedRedirect;
import '../../domain/entities/account_deletion_info.dart';
import '../../domain/repositories/account_deletion_repository.dart';

class DeleteAccountState extends Equatable {
  const DeleteAccountState({
    this.info,
    this.codeSent = false,
    this.busy = false,
    this.failure,
  });

  /// Null until the server has answered.
  final AccountDeletionInfo? info;

  /// A code is on its way to the user's phone.
  final bool codeSent;
  final bool busy;

  /// Why the last request failed. Null again as soon as the next one starts.
  final Failure? failure;

  DeleteAccountState copyWith({
    AccountDeletionInfo? info,
    bool? codeSent,
    bool busy = false,
    Failure? failure,
  }) => DeleteAccountState(
    info: info ?? this.info,
    codeSent: codeSent ?? this.codeSent,
    busy: busy,
    failure: failure,
  );

  @override
  List<Object?> get props => [info, codeSent, busy, failure];
}

/// Deletes the account in three steps: shows what is lost, sends a code, and
/// deletes with that code.
@injectable
class DeleteAccountCubit extends Cubit<DeleteAccountState> {
  DeleteAccountCubit(this._repository) : super(const DeleteAccountState());

  final AccountDeletionRepository _repository;

  Future<void> load() async {
    if (state.busy) return;
    emit(state.copyWith(busy: true));
    await _loadInfo();
  }

  Future<void> sendCode() async {
    if (state.busy) return;
    emit(state.copyWith(busy: true));
    final result = await _repository.sendCode();
    if (isClosed) return;
    await result.fold(
      _onRefused,
      (_) async => emit(state.copyWith(codeSent: true)),
    );
  }

  Future<void> confirm(String code) async {
    if (state.busy) return;
    emit(state.copyWith(busy: true));
    final result = await _repository.confirm(code);
    await result.fold(
      (failure) async {
        if (!isClosed) await _onRefused(failure);
      },
      // Also when the page was closed: the account does not exist any more.
      // `busy` stays, so nothing can be tapped until the login page opens.
      (_) async =>
          globalOnUnauthorizedRedirect?.call(reason: 'account_deleted'),
    );
  }

  /// 409: something new stands in the way, so the page has to show it.
  Future<void> _onRefused(Failure failure) async {
    if (failure is ServerFailure && failure.statusCode == 409) {
      return _loadInfo();
    }
    emit(state.copyWith(failure: failure));
  }

  Future<void> _loadInfo() async {
    final result = await _repository.info();
    if (isClosed) return;
    emit(
      result.fold(
        (failure) => state.copyWith(failure: failure),
        (info) => state.copyWith(
          info: info,
          codeSent: state.codeSent && info.blockers.isEmpty,
        ),
      ),
    );
  }
}
