import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../domain/entities/fuel_failure.dart';
import '../../domain/entities/fuel_prices.dart';
import '../../domain/repositories/stations_repository.dart';

class FuelPricesState extends Equatable {
  const FuelPricesState({
    this.prices,
    this.loaded = false,
    this.error,
    this.syncedAt,
  });

  final FuelPrices? prices;

  /// The cache has answered once.
  final bool loaded;

  /// Why the last refresh failed ([FuelErrorCode.pricesUnavailable] when the
  /// server has no prices yet).
  final FuelErrorCode? error;

  /// When the prices last came from the server.
  final DateTime? syncedAt;

  bool get offline => error == FuelErrorCode.offline;

  FuelPricesState copyWith({
    FuelPrices? prices,
    bool? loaded,
    FuelErrorCode? error,
    bool clearError = false,
    DateTime? syncedAt,
  }) => FuelPricesState(
    prices: prices ?? this.prices,
    loaded: loaded ?? this.loaded,
    error: clearError ? null : (error ?? this.error),
    syncedAt: syncedAt ?? this.syncedAt,
  );

  @override
  List<Object?> get props => [prices, loaded, error, syncedAt];
}

/// The published price of each fuel type (FR-084). Anyone can open it.
@injectable
class FuelPricesCubit extends Cubit<FuelPricesState> {
  FuelPricesCubit(this._stations) : super(const FuelPricesState());

  final StationsRepository _stations;
  StreamSubscription<FuelPrices?>? _sub;

  Future<void> open() async {
    _sub ??= _stations.watchPrices().listen((p) {
      if (!isClosed) emit(state.copyWith(prices: p, loaded: true));
    });
    await refresh();
  }

  Future<void> refresh() async {
    final result = await _stations.refreshPrices();
    if (isClosed) return;
    final synced = await _stations.lastSyncedAt('prices');
    if (isClosed) return;
    result.fold(
      (f) =>
          emit(state.copyWith(error: f.code, loaded: true, syncedAt: synced)),
      (_) => emit(
        state.copyWith(clearError: true, loaded: true, syncedAt: synced),
      ),
    );
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    return super.close();
  }
}
