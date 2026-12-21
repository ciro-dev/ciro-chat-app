import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fpdart/fpdart.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/error/failures.dart';
import '../../../../core/services/biometric_gate_service.dart';
import '../../../../core/services/idempotency_key_service.dart';
import '../../domain/entities/activity_item.dart';
import '../../domain/entities/child_summary.dart';
import '../../domain/entities/money.dart';
import '../../domain/repositories/allowance_repository.dart';
import '../../domain/repositories/family_repository.dart';
import '../widgets/allowance_error_text.dart';

/// A parent action on one child that moves money or changes the card.
enum ChildAction { topUp, pullBack, pauseCard, resumeCard, payNow, unlink }

enum ChildActionStatus { idle, working, success, cancelled, failure }

class ChildDetailState extends Equatable {
  final String childId;
  final ChildSummary? summary;
  final ChildListItem? item;
  final bool refreshing;
  final String? errorCode;

  /// The latest money / card action and how it went. The page shows a message
  /// for `success`, `cancelled` and `failure`, then calls `acknowledgeAction`.
  final ChildAction? action;
  final ChildActionStatus actionStatus;
  final String? actionErrorCode;

  /// The child's activity, newest first, straight from the cache (US7).
  final List<ActivityItem> transactions;
  final bool hasMoreTransactions;
  final bool loadingMore;

  /// The balance that went back to the parent after a successful unlink (US8).
  final Money? unlinkedReturned;

  const ChildDetailState({
    this.childId = '',
    this.summary,
    this.item,
    this.refreshing = false,
    this.errorCode,
    this.action,
    this.actionStatus = ChildActionStatus.idle,
    this.actionErrorCode,
    this.transactions = const [],
    this.hasMoreTransactions = false,
    this.loadingMore = false,
    this.unlinkedReturned,
  });

  String get name => summary?.childName.isNotEmpty == true
      ? summary!.childName
      : (item?.name ?? '');

  bool get actionRunning => actionStatus == ChildActionStatus.working;

  ChildDetailState copyWith({
    ChildSummary? summary,
    ChildListItem? item,
    bool? refreshing,
    String? errorCode,
    bool clearError = false,
    ChildAction? action,
    ChildActionStatus? actionStatus,
    String? actionErrorCode,
    bool resetAction = false,
    List<ActivityItem>? transactions,
    bool? hasMoreTransactions,
    bool? loadingMore,
    Money? unlinkedReturned,
  }) => ChildDetailState(
    childId: childId,
    summary: summary ?? this.summary,
    item: item ?? this.item,
    refreshing: refreshing ?? this.refreshing,
    errorCode: clearError ? null : (errorCode ?? this.errorCode),
    action: resetAction ? null : (action ?? this.action),
    actionStatus: resetAction
        ? ChildActionStatus.idle
        : (actionStatus ?? this.actionStatus),
    actionErrorCode: resetAction
        ? null
        : (actionErrorCode ??
              (actionStatus == null ? this.actionErrorCode : null)),
    transactions: transactions ?? this.transactions,
    hasMoreTransactions: hasMoreTransactions ?? this.hasMoreTransactions,
    loadingMore: loadingMore ?? this.loadingMore,
    unlinkedReturned: unlinkedReturned ?? this.unlinkedReturned,
  );

  @override
  List<Object?> get props => [
    childId,
    summary,
    item,
    refreshing,
    errorCode,
    action,
    actionStatus,
    actionErrorCode,
    transactions,
    hasMoreTransactions,
    loadingMore,
    unlinkedReturned,
  ];
}

/// Parent's view of one child: figures, money controls (US6), card control
/// (US6) and Pay now (US3). Every money move and card change waits for the
/// device unlock first (FR-014) and is online-only (constitution III).
@injectable
class ChildDetailCubit extends Cubit<ChildDetailState> {
  ChildDetailCubit(
    this._allowanceRepository,
    this._familyRepository,
    this._gate,
    this._keys,
  ) : super(const ChildDetailState());

  final AllowanceRepository _allowanceRepository;
  final FamilyRepository _familyRepository;
  final BiometricGateService _gate;
  final IdempotencyKeyService _keys;
  StreamSubscription<ChildSummary?>? _summarySub;
  StreamSubscription<List<ChildListItem>>? _childrenSub;
  StreamSubscription<List<ActivityItem>>? _transactionsSub;
  String? _nextCursor;
  bool _loadedFirstPage = false;

  /// Idempotency keys by intent (`<action>:<halalas>`). A key is made once
  /// per intent and reused when the same intent is retried after a failure,
  /// so a request that did reach the server is never applied twice. It is
  /// dropped when the intent succeeds.
  final Map<String, String> _intentKeys = {};

  void load(String childId) {
    emit(ChildDetailState(childId: childId));
    _summarySub?.cancel();
    _childrenSub?.cancel();
    _transactionsSub?.cancel();
    _nextCursor = null;
    _loadedFirstPage = false;
    _transactionsSub = _allowanceRepository.watchTransactions(childId).listen((
      items,
    ) {
      emit(state.copyWith(transactions: items));
    });
    _summarySub = _allowanceRepository.watchChildSummary(childId).listen((
      summary,
    ) {
      if (summary != null) emit(state.copyWith(summary: summary));
    });
    _childrenSub = _familyRepository.watchChildren().listen((children) {
      for (final child in children) {
        if (child.childId == childId) {
          emit(state.copyWith(item: child));
          return;
        }
      }
    });
    refresh();
  }

  Future<void> refresh() async {
    final childId = state.childId;
    if (childId.isEmpty) return;
    emit(state.copyWith(refreshing: true));
    final result = await _allowanceRepository.refreshChildSummary(childId);
    final page = await _allowanceRepository.fetchChildTransactions(childId);
    if (isClosed) return;
    page.fold((_) {}, (p) {
      _loadedFirstPage = true;
      _nextCursor = p.nextCursor;
      emit(state.copyWith(hasMoreTransactions: p.hasMore));
    });
    final failure =
        result.fold((f) => f, (_) => null) ?? page.fold((f) => f, (_) => null);
    if (failure == null) {
      emit(state.copyWith(refreshing: false, clearError: true));
    } else {
      emit(
        state.copyWith(
          refreshing: false,
          errorCode: allowanceErrorCodeOf(failure) ?? 'generic',
        ),
      );
    }
  }

  /// Loads the next older page of the child's activity (US7).
  Future<void> loadMoreTransactions() async {
    final cursor = _nextCursor;
    if (state.loadingMore ||
        !_loadedFirstPage ||
        cursor == null ||
        state.childId.isEmpty)
      return;
    emit(state.copyWith(loadingMore: true));
    final page = await _allowanceRepository.fetchChildTransactions(
      state.childId,
      cursor: cursor,
    );
    if (isClosed) return;
    page.fold(
      (failure) => emit(
        state.copyWith(
          loadingMore: false,
          errorCode: allowanceErrorCodeOf(failure) ?? 'generic',
        ),
      ),
      (p) {
        _nextCursor = p.nextCursor;
        emit(
          state.copyWith(loadingMore: false, hasMoreTransactions: p.hasMore),
        );
      },
    );
  }

  // ── Money moves (US6) ───────────────────────────────────────────────────

  /// Parent wallet → child. [reason] is the localized unlock prompt.
  Future<void> topUp(Money amount, {required String reason}) {
    return _move(
      ChildAction.topUp,
      amount,
      reason,
      (key) => _allowanceRepository.topUp(state.childId, amount, key),
    );
  }

  /// Child → parent wallet. An amount above the cached balance is refused
  /// here (US6-3); the server checks it again.
  Future<void> pullBack(Money amount, {required String reason}) {
    final balance = state.summary?.balance;
    if (amount.isPositive &&
        balance != null &&
        amount > balance &&
        !state.actionRunning) {
      _fail(ChildAction.pullBack, 'AMOUNT_EXCEEDS_CHILD_BALANCE');
      return Future.value();
    }
    return _move(
      ChildAction.pullBack,
      amount,
      reason,
      (key) => _allowanceRepository.pullBack(state.childId, amount, key),
    );
  }

  Future<void> _move<T>(
    ChildAction action,
    Money amount,
    String reason,
    Future<Either<Failure, T>> Function(String key) call,
  ) async {
    if (state.actionRunning || state.childId.isEmpty) return;
    if (!amount.isPositive) {
      _fail(action, 'generic');
      return;
    }
    if (!await _confirmed(action, reason)) return;

    final intent = '${action.name}:${amount.halalas}';
    final key = _intentKeys.putIfAbsent(intent, _keys.next);
    final result = await call(key);
    if (isClosed) return;
    result.fold(
      (failure) => _fail(action, allowanceErrorCodeOf(failure) ?? 'generic'),
      (_) {
        _intentKeys.remove(intent);
        emit(
          state.copyWith(
            action: action,
            actionStatus: ChildActionStatus.success,
          ),
        );
      },
    );
  }

  // ── Card (US6) ──────────────────────────────────────────────────────────

  Future<void> pauseCard({required String reason}) => _simple(
    ChildAction.pauseCard,
    reason,
    () => _allowanceRepository.pauseCard(state.childId),
  );

  Future<void> resumeCard({required String reason}) => _simple(
    ChildAction.resumeCard,
    reason,
    () => _allowanceRepository.resumeCard(state.childId),
  );

  // ── Pay now (US3) ───────────────────────────────────────────────────────

  /// Pays the failed payout shown in the summary (FR-032).
  Future<void> payNow({required String reason}) {
    final payout = state.summary?.failedPayout;
    if (payout == null) return Future.value();
    return _simple(
      ChildAction.payNow,
      reason,
      () => _allowanceRepository.payNow(state.childId, payout.payoutId),
    );
  }

  // ── Unlink (US8) ────────────────────────────────────────────────────────

  /// Unlinks the child: the whole balance goes back to the parent's wallet and
  /// the pending request is cancelled. Behind the device unlock; online-only.
  Future<void> unlink({required String reason}) async {
    if (state.actionRunning || state.childId.isEmpty) return;
    if (!await _confirmed(ChildAction.unlink, reason)) return;
    final result = await _familyRepository.unlinkChild(state.childId);
    if (isClosed) return;
    result.fold(
      (failure) =>
          _fail(ChildAction.unlink, allowanceErrorCodeOf(failure) ?? 'generic'),
      (returned) => emit(
        state.copyWith(
          action: ChildAction.unlink,
          actionStatus: ChildActionStatus.success,
          unlinkedReturned: returned,
        ),
      ),
    );
  }

  Future<void> _simple<T>(
    ChildAction action,
    String reason,
    Future<Either<Failure, T>> Function() call,
  ) async {
    if (state.actionRunning || state.childId.isEmpty) return;
    if (!await _confirmed(action, reason)) return;
    final result = await call();
    if (isClosed) return;
    result.fold(
      (failure) => _fail(action, allowanceErrorCodeOf(failure) ?? 'generic'),
      (_) => emit(
        state.copyWith(action: action, actionStatus: ChildActionStatus.success),
      ),
    );
  }

  /// Runs the device unlock and moves to `working`. Returns false (after
  /// setting `cancelled` / `failure`) when nothing may be sent.
  Future<bool> _confirmed(ChildAction action, String reason) async {
    emit(
      state.copyWith(action: action, actionStatus: ChildActionStatus.working),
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
            actionStatus: ChildActionStatus.cancelled,
          ),
        );
        return false;
      case BiometricResult.unavailable:
        _fail(action, 'BIOMETRIC_UNAVAILABLE');
        return false;
    }
  }

  void _fail(ChildAction action, String code) => emit(
    state.copyWith(
      action: action,
      actionStatus: ChildActionStatus.failure,
      actionErrorCode: code,
    ),
  );

  /// The page has shown the outcome.
  void acknowledgeAction() => emit(state.copyWith(resetAction: true));

  @override
  Future<void> close() async {
    await _summarySub?.cancel();
    await _childrenSub?.cancel();
    await _transactionsSub?.cancel();
    return super.close();
  }
}
