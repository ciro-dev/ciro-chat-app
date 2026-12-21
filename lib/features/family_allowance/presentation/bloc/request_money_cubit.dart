import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../data/models/request_models.dart';
import '../../domain/entities/allowance_request.dart';
import '../../domain/entities/child_summary.dart';
import '../../domain/entities/money.dart';
import '../../domain/repositories/allowance_repository.dart';
import '../../domain/repositories/allowance_requests_repository.dart';
import '../widgets/allowance_error_text.dart';
import '../../../../core/error/failures.dart';

enum RequestMoneyStatus { idle, sending, sent, cancelling, cancelled, failure }

/// The one request amounts the child can pick without typing (spec: presets).
const List<int> kRequestPresetRiyals = [5, 10, 20, 50];

class RequestMoneyState extends Equatable {
  final Money? amount;
  final RequestReason? reason;
  final RequestMoneyStatus status;
  final String? errorCode;

  /// The child's pending request, if any: the form is replaced by this view.
  final AllowanceRequest? pending;

  /// Most recent answered request from the last 24 h (for the status chip).
  final AllowanceRequest? lastResolved;

  /// The most the server accepts in one request (`summary.limits.maxRequest`).
  final Money? maxRequest;

  const RequestMoneyState({
    this.amount,
    this.reason,
    this.status = RequestMoneyStatus.idle,
    this.errorCode,
    this.pending,
    this.lastResolved,
    this.maxRequest,
  });

  bool get isBusy =>
      status == RequestMoneyStatus.sending ||
      status == RequestMoneyStatus.cancelling;

  bool get canSend =>
      !isBusy &&
      pending == null &&
      amount != null &&
      amount!.isPositive &&
      reason != null;

  RequestMoneyState copyWith({
    Money? amount,
    RequestReason? reason,
    RequestMoneyStatus? status,
    String? errorCode,
    bool clearError = false,
    AllowanceRequest? pending,
    bool clearPending = false,
    AllowanceRequest? lastResolved,
    Money? maxRequest,
  }) => RequestMoneyState(
    amount: amount ?? this.amount,
    reason: reason ?? this.reason,
    status: status ?? this.status,
    errorCode: clearError ? null : (errorCode ?? this.errorCode),
    pending: clearPending ? null : (pending ?? this.pending),
    lastResolved: lastResolved ?? this.lastResolved,
    maxRequest: maxRequest ?? this.maxRequest,
  );

  @override
  List<Object?> get props => [
    amount,
    reason,
    status,
    errorCode,
    pending,
    lastResolved,
    maxRequest,
  ];
}

/// The child asks for more money (FR-050–052).
///
/// Online-only: when the device is offline the request is NOT queued; the
/// state says it needs a connection (FR-073, constitution III). One request
/// at a time: a conflict shows the pending request instead (US5-2).
@injectable
class RequestMoneyCubit extends Cubit<RequestMoneyState> {
  RequestMoneyCubit(this._requests, this._allowance)
    : super(const RequestMoneyState());

  final AllowanceRequestsRepository _requests;
  final AllowanceRepository _allowance;
  StreamSubscription<List<AllowanceRequest>>? _mineSub;
  StreamSubscription<ChildSelf?>? _selfSub;

  void start() {
    _mineSub ??= _requests.watchMyRequests().listen((list) {
      AllowanceRequest? pending;
      for (final r in list) {
        if (r.status == RequestStatus.pending) {
          pending = r;
          break;
        }
      }
      emit(
        pending == null
            ? state.copyWith(clearPending: true)
            : state.copyWith(pending: pending),
      );
    });
    _selfSub ??= _allowance.watchChildSelf().listen((self) {
      final summary = self?.summary;
      if (summary == null) return;
      emit(
        state.copyWith(
          maxRequest: summary.limits.maxRequest.isPositive
              ? summary.limits.maxRequest
              : null,
          lastResolved: summary.lastResolvedRequest,
        ),
      );
    });
    refresh();
  }

  /// Loads the child's requests and figures (so a pending request created on
  /// the watch shows up here too).
  Future<void> refresh() async {
    await _requests.refreshMine();
    await _allowance.refreshMySummary();
  }

  void selectAmount(Money amount) => emit(
    state.copyWith(
      amount: amount,
      clearError: true,
      status: RequestMoneyStatus.idle,
    ),
  );

  void selectReason(RequestReason reason) => emit(
    state.copyWith(
      reason: reason,
      clearError: true,
      status: RequestMoneyStatus.idle,
    ),
  );

  Future<void> send() async {
    final amount = state.amount;
    final reason = state.reason;
    if (state.isBusy || state.pending != null) return;
    if (amount == null || !amount.isPositive || reason == null) {
      _fail('generic');
      return;
    }
    final max = state.maxRequest;
    if (max != null && amount > max) {
      _fail('generic');
      return;
    }
    emit(state.copyWith(status: RequestMoneyStatus.sending, clearError: true));
    final result = await _requests.create(amount, reason, RequestSource.phone);
    if (isClosed) return;
    await result.fold((failure) async => _onCreateFailure(failure), (
      request,
    ) async {
      emit(
        state.copyWith(
          status: RequestMoneyStatus.sent,
          pending: request,
          clearError: true,
        ),
      );
      // The home figures show the new pending request after this refresh.
      await _allowance.refreshMySummary();
    });
  }

  void _onCreateFailure(Failure failure) {
    final code = allowanceErrorCodeOf(failure);
    final pending = failure is ServerFailure
        ? requestFromFailureData(failure.data, 'pending')
        : null;
    if (code == 'REQUEST_ALREADY_PENDING' && pending != null) {
      // US5-2: show the request that is already waiting; nothing was sent.
      emit(
        state.copyWith(
          status: RequestMoneyStatus.idle,
          pending: pending,
          errorCode: code,
        ),
      );
      return;
    }
    // OFFLINE included: never queued, the user is told it needs a connection.
    _fail(code ?? 'generic');
  }

  Future<void> cancelPending() async {
    final pending = state.pending;
    if (pending == null || state.isBusy) return;
    emit(
      state.copyWith(status: RequestMoneyStatus.cancelling, clearError: true),
    );
    final result = await _requests.cancel(pending.id);
    if (isClosed) return;
    await result.fold(
      (failure) async {
        // REQUEST_ALREADY_RESOLVED: the cache now holds the real state.
        _fail(allowanceErrorCodeOf(failure) ?? 'generic');
        await _requests.refreshMine();
      },
      (_) async {
        emit(
          state.copyWith(
            status: RequestMoneyStatus.cancelled,
            clearPending: true,
          ),
        );
        await _allowance.refreshMySummary();
      },
    );
  }

  void acknowledge() =>
      emit(state.copyWith(status: RequestMoneyStatus.idle, clearError: true));

  void _fail(String code) =>
      emit(state.copyWith(status: RequestMoneyStatus.failure, errorCode: code));

  @override
  Future<void> close() async {
    await _mineSub?.cancel();
    await _selfSub?.cancel();
    return super.close();
  }
}
