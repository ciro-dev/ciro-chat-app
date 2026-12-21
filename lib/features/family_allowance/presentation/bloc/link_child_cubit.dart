import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../domain/entities/child_summary.dart';
import '../../domain/entities/family_role.dart';
import '../../domain/entities/link_code.dart';
import '../../domain/repositories/family_repository.dart';
import '../widgets/allowance_error_text.dart';

enum LinkChildStatus {
  creating,
  showingCode,
  claimed,
  confirming,
  linked,
  expired,
  failure,
}

class LinkChildState extends Equatable {
  final LinkChildStatus status;
  final LinkCode? code;
  final Duration remaining;
  final FamilyMember? child;
  final ChildListItem? linkedChild;
  final String? errorCode;

  const LinkChildState({
    this.status = LinkChildStatus.creating,
    this.code,
    this.remaining = Duration.zero,
    this.child,
    this.linkedChild,
    this.errorCode,
  });

  LinkChildState copyWith({
    LinkChildStatus? status,
    LinkCode? code,
    Duration? remaining,
    FamilyMember? child,
    ChildListItem? linkedChild,
    String? errorCode,
    bool clearError = false,
  }) => LinkChildState(
    status: status ?? this.status,
    code: code ?? this.code,
    remaining: remaining ?? this.remaining,
    child: child ?? this.child,
    linkedChild: linkedChild ?? this.linkedChild,
    errorCode: clearError ? null : (errorCode ?? this.errorCode),
  );

  @override
  List<Object?> get props => [
    status,
    code,
    remaining,
    child,
    linkedChild,
    errorCode,
  ];
}

/// Parent side of linking: QR code with countdown, the child's claim, then
/// the parent's confirmation (FR-001..003).
@injectable
class LinkChildCubit extends Cubit<LinkChildState> {
  LinkChildCubit(this._repository, {@ignoreParam DateTime Function()? clock})
    : _clock = clock ?? DateTime.now,
      super(const LinkChildState());

  final FamilyRepository _repository;
  final DateTime Function() _clock;
  Timer? _ticker;
  StreamSubscription<LinkClaim>? _claimsSub;

  Future<void> start() async {
    _ticker?.cancel();
    emit(const LinkChildState(status: LinkChildStatus.creating));
    _claimsSub ??= _repository.watchLinkClaims().listen(_onClaim);
    final result = await _repository.createLinkCode();
    if (isClosed) return;
    result.fold(
      (failure) => emit(
        LinkChildState(
          status: LinkChildStatus.failure,
          errorCode: allowanceErrorCodeOf(failure),
        ),
      ),
      (code) {
        emit(
          LinkChildState(
            status: LinkChildStatus.showingCode,
            code: code,
            remaining: _remainingFor(code),
          ),
        );
        _ticker = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
      },
    );
  }

  Duration _remainingFor(LinkCode code) {
    final left = code.expiresAt.difference(_clock());
    return left.isNegative ? Duration.zero : Duration(seconds: left.inSeconds);
  }

  void _tick() {
    final code = state.code;
    if (code == null || isClosed) return;
    final remaining = _remainingFor(code);
    final live =
        state.status == LinkChildStatus.showingCode ||
        state.status == LinkChildStatus.claimed ||
        state.status == LinkChildStatus.failure;
    if (remaining == Duration.zero && live) {
      _ticker?.cancel();
      emit(
        state.copyWith(
          status: LinkChildStatus.expired,
          remaining: Duration.zero,
        ),
      );
      return;
    }
    emit(state.copyWith(remaining: remaining));
  }

  void _onClaim(LinkClaim claim) {
    if (isClosed || state.status != LinkChildStatus.showingCode) return;
    emit(
      state.copyWith(
        status: LinkChildStatus.claimed,
        child: claim.child,
        clearError: true,
      ),
    );
  }

  /// The socket is off while the app is in the background, so a claim may
  /// have been missed: ask the server.
  Future<void> onResumed() async {
    if (state.status != LinkChildStatus.showingCode) return;
    final result = await _repository.getCurrentLinkCode();
    if (isClosed || state.status != LinkChildStatus.showingCode) return;
    result.fold(
      (failure) {
        if (allowanceErrorCodeOf(failure) == 'LINK_CODE_INVALID_OR_EXPIRED') {
          _ticker?.cancel();
          emit(
            state.copyWith(
              status: LinkChildStatus.expired,
              remaining: Duration.zero,
            ),
          );
        }
      },
      (current) {
        final child = current.claimedBy;
        if (current.state == LinkCodeState.claimed && child != null) {
          emit(state.copyWith(status: LinkChildStatus.claimed, child: child));
        }
      },
    );
  }

  Future<void> confirm() async {
    if (state.status != LinkChildStatus.claimed &&
        state.status != LinkChildStatus.failure)
      return;
    if (state.child == null) return;
    emit(state.copyWith(status: LinkChildStatus.confirming, clearError: true));
    final result = await _repository.confirmLink();
    if (isClosed) return;
    result.fold(
      (failure) {
        final code = allowanceErrorCodeOf(failure);
        if (code == 'LINK_CODE_INVALID_OR_EXPIRED') {
          _ticker?.cancel();
          emit(
            state.copyWith(
              status: LinkChildStatus.expired,
              remaining: Duration.zero,
            ),
          );
        } else {
          emit(
            state.copyWith(
              status: LinkChildStatus.failure,
              errorCode: code ?? 'generic',
            ),
          );
        }
      },
      (child) {
        _ticker?.cancel();
        emit(
          state.copyWith(status: LinkChildStatus.linked, linkedChild: child),
        );
      },
    );
  }

  Future<void> newCode() => start();

  bool get _hasUnusedCode =>
      state.code != null &&
      state.status != LinkChildStatus.linked &&
      state.status != LinkChildStatus.expired;

  @override
  Future<void> close() async {
    _ticker?.cancel();
    if (_hasUnusedCode) {
      _repository.cancelLinkCode().ignore();
    }
    await _claimsSub?.cancel();
    return super.close();
  }
}
