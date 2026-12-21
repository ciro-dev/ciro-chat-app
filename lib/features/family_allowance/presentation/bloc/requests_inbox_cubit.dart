import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/services/biometric_gate_service.dart';
import '../../data/models/request_models.dart';
import '../../domain/entities/allowance_request.dart';
import '../../domain/entities/money.dart';
import '../../domain/repositories/allowance_requests_repository.dart';
import '../widgets/allowance_error_text.dart';

enum RequestActionStatus { idle, working, success, cancelled, failure }

/// What the parent did to a request.
enum RequestAction { approve, decline }

/// The longest note a parent can add (FR-054).
const int kRequestNoteMaxLength = 140;

class RequestsInboxState extends Equatable {
  /// Requests waiting for an answer (all children), newest first.
  final List<AllowanceRequest> pending;

  /// Answered requests, newest first.
  final List<AllowanceRequest> resolved;
  final bool loading;
  final String? errorCode;

  /// The request open in the sheet. After a conflict it is the request as the
  /// server has it now ("already answered", FR-056).
  final AllowanceRequest? selected;
  final RequestAction? action;
  final RequestActionStatus actionStatus;
  final String? actionErrorCode;

  const RequestsInboxState({
    this.pending = const [],
    this.resolved = const [],
    this.loading = false,
    this.errorCode,
    this.selected,
    this.action,
    this.actionStatus = RequestActionStatus.idle,
    this.actionErrorCode,
  });

  bool get working => actionStatus == RequestActionStatus.working;

  RequestsInboxState copyWith({
    List<AllowanceRequest>? pending,
    List<AllowanceRequest>? resolved,
    bool? loading,
    String? errorCode,
    bool clearError = false,
    AllowanceRequest? selected,
    bool clearSelected = false,
    RequestAction? action,
    RequestActionStatus? actionStatus,
    String? actionErrorCode,
    bool resetAction = false,
  }) => RequestsInboxState(
    pending: pending ?? this.pending,
    resolved: resolved ?? this.resolved,
    loading: loading ?? this.loading,
    errorCode: clearError ? null : (errorCode ?? this.errorCode),
    selected: clearSelected ? null : (selected ?? this.selected),
    action: resetAction ? null : (action ?? this.action),
    actionStatus: resetAction
        ? RequestActionStatus.idle
        : (actionStatus ?? this.actionStatus),
    actionErrorCode: resetAction
        ? null
        : (actionErrorCode ??
              (actionStatus == null ? this.actionErrorCode : null)),
  );

  @override
  List<Object?> get props => [
    pending,
    resolved,
    loading,
    errorCode,
    selected,
    action,
    actionStatus,
    actionErrorCode,
  ];
}

/// The parent's inbox of requests and the answer sheet (FR-053–057). Every
/// answer waits for the device unlock first (FR-014); answers made from the
/// notification's own buttons go through `NotificationActionService` instead,
/// because iOS already asked for the unlock there.
@injectable
class RequestsInboxCubit extends Cubit<RequestsInboxState> {
  RequestsInboxCubit(this._requests, this._gate)
    : super(const RequestsInboxState());

  final AllowanceRequestsRepository _requests;
  final BiometricGateService _gate;
  StreamSubscription<List<AllowanceRequest>>? _pendingSub;

  void start() {
    _pendingSub ??= _requests.watchPendingRequests().listen((list) {
      emit(state.copyWith(pending: list));
      // Keep the open sheet in step with the cache (e.g. answered elsewhere).
      final open = state.selected;
      if (open != null) {
        for (final r in list) {
          if (r.id == open.id) {
            emit(state.copyWith(selected: r));
            break;
          }
        }
      }
    });
    refresh();
  }

  Future<void> refresh() async {
    emit(state.copyWith(loading: true));
    final pending = await _requests.refreshForParent(pending: true);
    final resolved = await _requests.refreshForParent(pending: false);
    if (isClosed) return;
    final failure =
        pending.fold((f) => f, (_) => null) ??
        resolved.fold((f) => f, (_) => null);
    resolved.fold((_) {}, (page) => emit(state.copyWith(resolved: page.items)));
    emit(
      state.copyWith(
        loading: false,
        errorCode: failure == null
            ? null
            : (allowanceErrorCodeOf(failure) ?? 'generic'),
        clearError: failure == null,
      ),
    );
  }

  /// Opens one request in the sheet: from the cache, else from the server.
  Future<void> open(String requestId) async {
    var request = await _requests.getCachedRequest(requestId);
    if (request == null) {
      await refresh();
      request =
          await _requests.getCachedRequest(requestId) ??
          _find(state.resolved, requestId);
    }
    if (isClosed) return;
    emit(
      request == null
          ? state.copyWith(clearSelected: true, errorCode: 'CHILD_NOT_FOUND')
          : state.copyWith(selected: request, clearError: true),
    );
  }

  AllowanceRequest? _find(List<AllowanceRequest> list, String id) {
    for (final r in list) {
      if (r.id == id) return r;
    }
    return null;
  }

  /// Approves [request] in full ([amount] == the request) or in part
  /// (0 < [amount] < the request). [reason] is the localized unlock prompt.
  Future<void> approve(
    AllowanceRequest request,
    Money amount, {
    String? note,
    required String reason,
  }) async {
    if (state.working) return;
    if (!amount.isPositive || amount > request.amount) {
      _fail(RequestAction.approve, 'APPROVED_AMOUNT_INVALID');
      return;
    }
    if (!await _confirmed(RequestAction.approve, reason)) return;
    final result = await _requests.approve(
      request.id,
      amount,
      note: _cleanNote(note),
    );
    if (isClosed) return;
    await result.fold(
      (failure) async => _onFailure(RequestAction.approve, request, failure),
      (done) async => emit(
        state.copyWith(
          action: RequestAction.approve,
          actionStatus: RequestActionStatus.success,
          selected: done.request,
        ),
      ),
    );
  }

  Future<void> decline(
    AllowanceRequest request, {
    String? note,
    required String reason,
  }) async {
    if (state.working) return;
    if (!await _confirmed(RequestAction.decline, reason)) return;
    final result = await _requests.decline(request.id, note: _cleanNote(note));
    if (isClosed) return;
    await result.fold(
      (failure) async => _onFailure(RequestAction.decline, request, failure),
      (done) async => emit(
        state.copyWith(
          action: RequestAction.decline,
          actionStatus: RequestActionStatus.success,
          selected: done,
        ),
      ),
    );
  }

  /// A conflict keeps the sheet on the request as the server has it now; an
  /// insufficient wallet keeps it pending with a message (US5-7).
  Future<void> _onFailure(
    RequestAction action,
    AllowanceRequest request,
    Failure failure,
  ) async {
    final code = allowanceErrorCodeOf(failure) ?? 'generic';
    if (code == 'REQUEST_ALREADY_RESOLVED') {
      final current = failure is ServerFailure
          ? requestFromFailureData(failure.data, 'request') ??
                await _requests.getCachedRequest(request.id)
          : await _requests.getCachedRequest(request.id);
      if (isClosed) return;
      emit(
        state.copyWith(
          action: action,
          actionStatus: RequestActionStatus.failure,
          actionErrorCode: code,
          selected: current ?? request,
        ),
      );
      return;
    }
    _fail(action, code);
  }

  Future<bool> _confirmed(RequestAction action, String reason) async {
    emit(
      state.copyWith(action: action, actionStatus: RequestActionStatus.working),
    );
    final gate = await _gate.confirm(reason);
    if (isClosed) return false;
    switch (gate) {
      case BiometricResult.passed:
        return true;
      case BiometricResult.cancelled:
        emit(
          state.copyWith(
            action: action,
            actionStatus: RequestActionStatus.cancelled,
          ),
        );
        return false;
      case BiometricResult.unavailable:
        _fail(action, 'BIOMETRIC_UNAVAILABLE');
        return false;
    }
  }

  String? _cleanNote(String? note) {
    final trimmed = note?.trim();
    if (trimmed == null || trimmed.isEmpty) return null;
    return trimmed.length > kRequestNoteMaxLength
        ? trimmed.substring(0, kRequestNoteMaxLength)
        : trimmed;
  }

  void _fail(RequestAction action, String code) => emit(
    state.copyWith(
      action: action,
      actionStatus: RequestActionStatus.failure,
      actionErrorCode: code,
    ),
  );

  /// The page has shown the outcome.
  void acknowledgeAction() => emit(state.copyWith(resetAction: true));

  @override
  Future<void> close() async {
    await _pendingSub?.cancel();
    return super.close();
  }
}
