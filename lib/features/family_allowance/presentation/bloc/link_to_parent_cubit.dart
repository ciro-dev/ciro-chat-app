import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../domain/entities/family_role.dart';
import '../../domain/entities/link_code.dart';
import '../../domain/repositories/family_repository.dart';
import '../widgets/allowance_error_text.dart';

enum LinkToParentStatus {
  scanning,
  invalidQr,
  previewing,
  preview,
  claiming,
  waiting,
  linked,
  failure,
}

class LinkToParentState extends Equatable {
  final LinkToParentStatus status;
  final String? code;
  final LinkPreview? preview;
  final String? errorCode;

  const LinkToParentState({
    this.status = LinkToParentStatus.scanning,
    this.code,
    this.preview,
    this.errorCode,
  });

  @override
  List<Object?> get props => [status, code, preview, errorCode];
}

/// Child side of linking: scan → preview (no side effects) → claim → wait
/// for the parent's confirmation, which arrives as `allowanceUpdated{linked}`
/// and turns the cached role into `child`.
@injectable
class LinkToParentCubit extends Cubit<LinkToParentState> {
  LinkToParentCubit(this._repository) : super(const LinkToParentState()) {
    _familySub = _repository.watchFamilyState().listen(_onFamilyState);
  }

  final FamilyRepository _repository;
  StreamSubscription<FamilyState>? _familySub;

  void _onFamilyState(FamilyState family) {
    if (isClosed) return;
    if (state.status == LinkToParentStatus.waiting &&
        family.role == FamilyRole.child) {
      emit(
        LinkToParentState(
          status: LinkToParentStatus.linked,
          code: state.code,
          preview: state.preview,
        ),
      );
    }
  }

  Future<void> onScanned(String? raw) async {
    if (state.status != LinkToParentStatus.scanning) return;
    final code = LinkCode.codeFromQrPayload(raw);
    if (code == null) {
      emit(const LinkToParentState(status: LinkToParentStatus.invalidQr));
      return;
    }
    emit(LinkToParentState(status: LinkToParentStatus.previewing, code: code));
    final result = await _repository.previewLinkCode(code);
    if (isClosed) return;
    result.fold(
      (failure) => emit(
        LinkToParentState(
          status: LinkToParentStatus.failure,
          code: code,
          errorCode: allowanceErrorCodeOf(failure) ?? 'generic',
        ),
      ),
      (preview) => emit(
        LinkToParentState(
          status: LinkToParentStatus.preview,
          code: code,
          preview: preview,
        ),
      ),
    );
  }

  Future<void> confirm() async {
    final code = state.code;
    if (state.status != LinkToParentStatus.preview || code == null) return;
    emit(
      LinkToParentState(
        status: LinkToParentStatus.claiming,
        code: code,
        preview: state.preview,
      ),
    );
    final result = await _repository.claimLinkCode(code);
    if (isClosed) return;
    result.fold(
      (failure) => emit(
        LinkToParentState(
          status: LinkToParentStatus.failure,
          code: code,
          preview: state.preview,
          errorCode: allowanceErrorCodeOf(failure) ?? 'generic',
        ),
      ),
      (_) => emit(
        LinkToParentState(
          status: LinkToParentStatus.waiting,
          code: code,
          preview: state.preview,
        ),
      ),
    );
  }

  /// Checks the server in case the `linked` event was missed while waiting.
  Future<void> onResumed() async {
    if (state.status != LinkToParentStatus.waiting) return;
    await _repository.refresh();
  }

  void scanAgain() => emit(const LinkToParentState());

  @override
  Future<void> close() async {
    await _familySub?.cancel();
    return super.close();
  }
}
