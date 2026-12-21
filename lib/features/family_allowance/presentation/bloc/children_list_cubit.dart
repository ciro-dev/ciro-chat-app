import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../domain/entities/child_summary.dart';
import '../../domain/entities/family_role.dart';
import '../../domain/repositories/family_repository.dart';
import '../widgets/allowance_error_text.dart';

class ChildrenListState extends Equatable {
  final List<ChildListItem> children;
  final FamilyRole role;
  final DateTime? syncedAt;
  final bool loaded;
  final bool refreshing;
  final String? errorCode;

  const ChildrenListState({
    this.children = const [],
    this.role = FamilyRole.none,
    this.syncedAt,
    this.loaded = false,
    this.refreshing = false,
    this.errorCode,
  });

  ChildrenListState copyWith({
    bool? refreshing,
    String? errorCode,
    bool clearError = false,
  }) => ChildrenListState(
    children: children,
    role: role,
    syncedAt: syncedAt,
    loaded: loaded,
    refreshing: refreshing ?? this.refreshing,
    errorCode: clearError ? null : (errorCode ?? this.errorCode),
  );

  @override
  List<Object?> get props => [
    children,
    role,
    syncedAt,
    loaded,
    refreshing,
    errorCode,
  ];
}

/// "My children" on the wallet home (US1, US7-1).
@injectable
class ChildrenListCubit extends Cubit<ChildrenListState> {
  ChildrenListCubit(this._repository) : super(const ChildrenListState());

  final FamilyRepository _repository;
  StreamSubscription<FamilyState>? _sub;

  void start() {
    _sub ??= _repository.watchFamilyState().listen((family) {
      emit(
        ChildrenListState(
          children: family.children,
          role: family.role,
          syncedAt: family.syncedAt,
          loaded: true,
          refreshing: state.refreshing,
          errorCode: state.errorCode,
        ),
      );
    });
    refresh();
  }

  Future<void> refresh() async {
    emit(state.copyWith(refreshing: true));
    final result = await _repository.refresh();
    if (isClosed) return;
    result.fold(
      (failure) => emit(
        state.copyWith(
          refreshing: false,
          errorCode: allowanceErrorCodeOf(failure) ?? 'generic',
        ),
      ),
      (_) => emit(state.copyWith(refreshing: false, clearError: true)),
    );
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    return super.close();
  }
}
