import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../domain/entities/family_role.dart';
import '../../domain/repositories/allowance_repository.dart';
import '../widgets/allowance_error_text.dart';

class ParentWalletState extends Equatable {
  final ParentWallet? wallet;
  final bool loaded;
  final bool refreshing;
  final String? errorCode;

  const ParentWalletState({
    this.wallet,
    this.loaded = false,
    this.refreshing = false,
    this.errorCode,
  });

  ParentWalletState copyWith({
    ParentWallet? wallet,
    bool clearWallet = false,
    bool? loaded,
    bool? refreshing,
    String? errorCode,
    bool clearError = false,
  }) => ParentWalletState(
    wallet: clearWallet ? null : (wallet ?? this.wallet),
    loaded: loaded ?? this.loaded,
    refreshing: refreshing ?? this.refreshing,
    errorCode: clearError ? null : (errorCode ?? this.errorCode),
  );

  @override
  List<Object?> get props => [wallet, loaded, refreshing, errorCode];
}

/// The signed-in user's real Ciro wallet balance (FR-026). It follows the
/// cache, so a top-up, pull-back or payout that writes the new balance there
/// updates every screen without another request. It also refreshes on start
/// and on app resume.
@injectable
class ParentWalletCubit extends Cubit<ParentWalletState> {
  ParentWalletCubit(this._repository) : super(const ParentWalletState());

  final AllowanceRepository _repository;
  StreamSubscription<ParentWallet?>? _sub;

  void start() {
    if (_sub != null) return;
    _sub = _repository.watchParentWallet().listen((wallet) {
      emit(
        state.copyWith(
          wallet: wallet,
          clearWallet: wallet == null,
          loaded: true,
        ),
      );
    });
    refresh();
  }

  Future<void> refresh() async {
    emit(state.copyWith(refreshing: true));
    final result = await _repository.refreshMyWallet();
    if (isClosed) return;
    result.fold(
      (failure) => emit(
        state.copyWith(
          refreshing: false,
          loaded: true,
          errorCode: allowanceErrorCodeOf(failure) ?? 'generic',
        ),
      ),
      (_) => emit(
        state.copyWith(refreshing: false, loaded: true, clearError: true),
      ),
    );
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    return super.close();
  }
}
