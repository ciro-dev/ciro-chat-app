import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../domain/entities/family_role.dart';
import '../../domain/repositories/family_repository.dart';
import '../widgets/allowance_error_text.dart';

class FamilyRoleState extends Equatable {
  final FamilyRole role;
  final FamilyMember? parent;
  final DateTime? syncedAt;
  final bool loaded;
  final bool isOffline;

  const FamilyRoleState({
    this.role = FamilyRole.none,
    this.parent,
    this.syncedAt,
    this.loaded = false,
    this.isOffline = false,
  });

  FamilyRoleState copyWith({bool? isOffline}) => FamilyRoleState(
    role: role,
    parent: parent,
    syncedAt: syncedAt,
    loaded: loaded,
    isOffline: isOffline ?? this.isOffline,
  );

  @override
  List<Object?> get props => [role, parent, syncedAt, loaded, isOffline];
}

/// Which wallet the user sees (FR-076). The state comes only from the cache,
/// so the logout `clearAll()` resets it to `none` with no extra V-A step.
@lazySingleton
class FamilyRoleCubit extends Cubit<FamilyRoleState> {
  FamilyRoleCubit(this._repository) : super(const FamilyRoleState());

  final FamilyRepository _repository;
  StreamSubscription<FamilyState>? _sub;

  /// Subscribes once, then refreshes; call again on app resume.
  void start() {
    _sub ??= _repository.watchFamilyState().listen((family) {
      emit(
        FamilyRoleState(
          role: family.role,
          parent: family.parent,
          syncedAt: family.syncedAt,
          loaded: true,
          isOffline: state.isOffline,
        ),
      );
    });
    refresh();
  }

  Future<void> refresh() async {
    final result = await _repository.refresh();
    if (isClosed) return;
    result.fold(
      (failure) => emit(
        state.copyWith(isOffline: allowanceErrorCodeOf(failure) == 'OFFLINE'),
      ),
      (_) => emit(state.copyWith(isOffline: false)),
    );
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    return super.close();
  }
}
