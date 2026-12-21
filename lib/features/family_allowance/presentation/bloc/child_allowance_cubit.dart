import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../domain/entities/activity_item.dart';
import '../../domain/entities/allowance_settings.dart';
import '../../domain/entities/child_summary.dart';
import '../../domain/entities/family_role.dart';
import '../../domain/repositories/allowance_repository.dart';
import '../../domain/repositories/family_repository.dart';
import '../widgets/allowance_error_text.dart';

class ChildAllowanceState extends Equatable {
  final ChildSummary? summary;
  final AllowanceSettings? settings;
  final FamilyMember? parent;

  /// When the cached figures were last confirmed by the server (FR-074).
  final DateTime? syncedAt;
  final bool loaded;
  final bool isOffline;
  final String? errorCode;

  /// The child's activity, newest first, straight from the cache.
  final List<ActivityItem> transactions;

  /// True while the server has older pages (`nextCursor` was returned).
  final bool hasMoreTransactions;
  final bool loadingMore;

  const ChildAllowanceState({
    this.summary,
    this.settings,
    this.parent,
    this.syncedAt,
    this.loaded = false,
    this.isOffline = false,
    this.errorCode,
    this.transactions = const [],
    this.hasMoreTransactions = false,
    this.loadingMore = false,
  });

  ChildAllowanceState copyWith({
    ChildSummary? summary,
    AllowanceSettings? settings,
    FamilyMember? parent,
    DateTime? syncedAt,
    bool? loaded,
    bool? isOffline,
    String? errorCode,
    bool clearError = false,
    List<ActivityItem>? transactions,
    bool? hasMoreTransactions,
    bool? loadingMore,
  }) => ChildAllowanceState(
    summary: summary ?? this.summary,
    settings: settings ?? this.settings,
    parent: parent ?? this.parent,
    syncedAt: syncedAt ?? this.syncedAt,
    loaded: loaded ?? this.loaded,
    isOffline: isOffline ?? this.isOffline,
    errorCode: clearError ? null : (errorCode ?? this.errorCode),
    transactions: transactions ?? this.transactions,
    hasMoreTransactions: hasMoreTransactions ?? this.hasMoreTransactions,
    loadingMore: loadingMore ?? this.loadingMore,
  );

  @override
  List<Object?> get props => [
    summary,
    settings,
    parent,
    syncedAt,
    loaded,
    isOffline,
    errorCode,
    transactions,
    hasMoreTransactions,
    loadingMore,
  ];
}

/// The child's own allowance home (FR-070/071): the three figures, the limits
/// and the activity list, all read from the cache (`child_self` and
/// `allowance_transactions`); network results only refill the cache. Offline,
/// the last known figures stay with their update time (FR-074).
@injectable
class ChildAllowanceCubit extends Cubit<ChildAllowanceState> {
  ChildAllowanceCubit(this._allowanceRepository, this._familyRepository)
    : super(const ChildAllowanceState());

  final AllowanceRepository _allowanceRepository;
  final FamilyRepository _familyRepository;
  StreamSubscription<ChildSelf?>? _selfSub;
  StreamSubscription<FamilyState>? _familySub;
  StreamSubscription<List<ActivityItem>>? _transactionsSub;
  String? _watchedChildId;
  String? _nextCursor;
  bool _loadedFirstPage = false;

  void start() {
    _selfSub ??= _allowanceRepository.watchChildSelf().listen((self) {
      emit(
        ChildAllowanceState(
          summary: self?.summary,
          settings: self?.settings,
          parent: state.parent,
          syncedAt: self?.syncedAt,
          loaded: true,
          isOffline: state.isOffline,
          errorCode: state.errorCode,
          transactions: self == null ? const [] : state.transactions,
          hasMoreTransactions: state.hasMoreTransactions,
          loadingMore: state.loadingMore,
        ),
      );
      _followTransactions(self?.childUserId);
    });
    _familySub ??= _familyRepository.watchFamilyState().listen((family) {
      if (family.parent != null) emit(state.copyWith(parent: family.parent));
    });
    refresh();
  }

  /// Re-subscribes the activity stream when the signed-in child changes (or
  /// goes away after logout / unlink).
  void _followTransactions(String? childId) {
    if (childId == _watchedChildId) return;
    _watchedChildId = childId;
    _transactionsSub?.cancel();
    _transactionsSub = null;
    if (childId == null || childId.isEmpty) return;
    _transactionsSub = _allowanceRepository.watchTransactions(childId).listen((
      items,
    ) {
      emit(state.copyWith(transactions: items));
    });
  }

  /// Figures, limits and the first page of activity.
  Future<void> refresh() async {
    final summary = await _allowanceRepository.refreshMySummary();
    final settings = await _allowanceRepository.refreshMySettings();
    final page = await _allowanceRepository.fetchMyTransactions();
    if (isClosed) return;
    page.fold((_) {}, (p) {
      _loadedFirstPage = true;
      _nextCursor = p.nextCursor;
      emit(state.copyWith(hasMoreTransactions: p.hasMore));
    });
    final failure =
        summary.fold((f) => f, (_) => null) ??
        settings.fold((f) => f, (_) => null) ??
        page.fold((f) => f, (_) => null);
    if (failure == null) {
      emit(state.copyWith(isOffline: false, clearError: true));
    } else {
      final code = allowanceErrorCodeOf(failure);
      emit(
        state.copyWith(
          isOffline: code == 'OFFLINE',
          errorCode: code ?? 'generic',
        ),
      );
    }
  }

  /// Loads the next older page of activity (infinite scroll).
  Future<void> loadMore() async {
    if (state.loadingMore || !_loadedFirstPage) return;
    final cursor = _nextCursor;
    if (cursor == null) return;
    emit(state.copyWith(loadingMore: true));
    final page = await _allowanceRepository.fetchMyTransactions(cursor: cursor);
    if (isClosed) return;
    page.fold(
      (failure) => emit(
        state.copyWith(
          loadingMore: false,
          isOffline: allowanceErrorCodeOf(failure) == 'OFFLINE',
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

  @override
  Future<void> close() async {
    await _selfSub?.cancel();
    await _familySub?.cancel();
    await _transactionsSub?.cancel();
    return super.close();
  }
}
