import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_failure.dart';
import '../../domain/entities/transaction_item.dart';
import '../../domain/repositories/fuel_transactions_repository.dart';

/// What one of the three evidence slots shows.
enum EvidenceKind {
  /// The server holds the photo.
  photo,

  /// The driver skipped this dashboard photo (G-34).
  skipped,

  /// The owner typed the pump reading (G-37): there is no pump photo.
  ownerEntered,

  /// No photo, and nothing says why (a session from before the photos
  /// were kept, or the detail has not loaded).
  missing,
}

class EvidenceSlot extends Equatable {
  const EvidenceSlot(this.step, this.kind);

  final CaptureStep step;
  final EvidenceKind kind;

  @override
  List<Object?> get props => [step, kind];
}

class FuelTransactionDetailState extends Equatable {
  const FuelTransactionDetailState({
    this.item,
    this.loaded = false,
    this.error,
  });

  final TransactionItem? item;

  /// The cache has answered once.
  final bool loaded;

  /// Why the detail could not be read and nothing is cached to show.
  final FuelErrorCode? error;

  /// The server's detail (B-16) has been read.
  bool get hasDetail => item?.transaction.detail != null;

  /// At least one photo can be opened.
  bool get evidenceAvailable => slots.any((s) => s.kind == EvidenceKind.photo);

  /// The three evidence slots, in capture order.
  List<EvidenceSlot> get slots {
    final detail = item?.transaction.detail;
    final readings = detail?.readings;
    EvidenceKind kindOf(CaptureStep step) {
      if (detail == null) return EvidenceKind.missing;
      if (detail.evidence.contains(step)) return EvidenceKind.photo;
      return switch (step) {
        CaptureStep.dashboardBefore when readings!.beforeSkipped =>
          EvidenceKind.skipped,
        CaptureStep.dashboardAfter when readings!.afterSkipped =>
          EvidenceKind.skipped,
        CaptureStep.pump when readings!.pumpEnteredByOwner =>
          EvidenceKind.ownerEntered,
        _ => EvidenceKind.missing,
      };
    }

    return [for (final s in CaptureStep.values) EvidenceSlot(s, kindOf(s))];
  }

  FuelTransactionDetailState copyWith({
    TransactionItem? item,
    bool clearItem = false,
    bool? loaded,
    FuelErrorCode? error,
    bool clearError = false,
  }) => FuelTransactionDetailState(
    item: clearItem ? null : (item ?? this.item),
    loaded: loaded ?? this.loaded,
    error: clearError ? null : (error ?? this.error),
  );

  @override
  List<Object?> get props => [item, loaded, error];
}

/// One transaction (FR-081). The screen follows the cache; opening it asks
/// the server for the detail and writes it to the cache.
@injectable
class FuelTransactionDetailCubit extends Cubit<FuelTransactionDetailState> {
  FuelTransactionDetailCubit(this._repository)
    : super(const FuelTransactionDetailState());

  final FuelTransactionsRepository _repository;
  StreamSubscription<TransactionItem?>? _sub;
  String? _id;

  Future<void> open(String id) async {
    _id = id;
    await _sub?.cancel();
    _sub = _repository.watchTransaction(id).listen((item) {
      if (isClosed) return;
      emit(
        item == null
            ? state.copyWith(clearItem: true, loaded: true)
            : state.copyWith(item: item, loaded: true, clearError: true),
      );
    });
    await refresh();
  }

  Future<void> refresh() async {
    final id = _id;
    if (id == null) return;
    final result = await _repository.refreshTransaction(id);
    if (isClosed) return;
    result.fold((f) {
      // A failed refresh keeps a cached transaction on screen.
      if (state.item == null) emit(state.copyWith(error: f.code, loaded: true));
    }, (_) => emit(state.copyWith(clearError: true)));
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    return super.close();
  }
}
