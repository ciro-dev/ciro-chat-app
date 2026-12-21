import 'dart:async';
import 'dart:math' as math;

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../domain/entities/fuel_failure.dart';
import '../../domain/entities/station.dart';
import '../../domain/repositories/stations_repository.dart';
import '../../domain/services/current_position_reader.dart';

/// A station and how far it is from the phone, when the phone's position is
/// known.
class StationEntry extends Equatable {
  const StationEntry(this.station, {this.distanceM});

  final Station station;
  final int? distanceM;

  @override
  List<Object?> get props => [station, distanceM];
}

class StationsState extends Equatable {
  const StationsState({
    this.entries = const [],
    this.loaded = false,
    this.locationKnown = false,
    this.locationResolved = false,
    this.error,
    this.syncedAt,
  });

  /// Active stations only. Nearest first when [locationKnown], else by name.
  final List<StationEntry> entries;
  final bool loaded;
  final bool locationKnown;

  /// The position request has finished (granted or not).
  final bool locationResolved;
  final FuelErrorCode? error;
  final DateTime? syncedAt;

  bool get offline => error == FuelErrorCode.offline;

  StationsState copyWith({
    List<StationEntry>? entries,
    bool? loaded,
    bool? locationKnown,
    bool? locationResolved,
    FuelErrorCode? error,
    bool clearError = false,
    DateTime? syncedAt,
  }) => StationsState(
    entries: entries ?? this.entries,
    loaded: loaded ?? this.loaded,
    locationKnown: locationKnown ?? this.locationKnown,
    locationResolved: locationResolved ?? this.locationResolved,
    error: clearError ? null : (error ?? this.error),
    syncedAt: syncedAt ?? this.syncedAt,
  );

  @override
  List<Object?> get props => [
    entries,
    loaded,
    locationKnown,
    locationResolved,
    error,
    syncedAt,
  ];
}

/// Partner stations (FR-085): the active ones, nearest first when the phone
/// shares its position and by name when it does not (G-32).
@injectable
class StationsCubit extends Cubit<StationsState> {
  StationsCubit(this._stations, this._position) : super(const StationsState());

  final StationsRepository _stations;
  final CurrentPositionReader _position;
  StreamSubscription<List<Station>>? _sub;
  List<Station> _all = const [];
  PositionGranted? _here;
  bool _located = false;

  Future<void> open() async {
    _sub ??= _stations.watchStations().listen((list) {
      _all = list;
      _emit(loaded: true);
    });
    // The position and the server are independent: neither waits for the
    // other, and neither failing hides the stations.
    final locate = _locate();
    await refresh();
    await locate;
  }

  Future<void> _locate() async {
    final result = await _position.currentPosition();
    if (isClosed) return;
    _here = result is PositionGranted ? result : null;
    _located = true;
    _emit();
  }

  Future<void> refresh() async {
    final result = await _stations.refreshStations();
    if (isClosed) return;
    final synced = await _stations.lastSyncedAt('stations');
    if (isClosed) return;
    result.fold(
      (f) =>
          emit(state.copyWith(error: f.code, loaded: true, syncedAt: synced)),
      (_) => emit(
        state.copyWith(clearError: true, loaded: true, syncedAt: synced),
      ),
    );
  }

  void _emit({bool loaded = false}) {
    if (isClosed) return;
    final here = _here;
    final entries = [
      for (final s in _all)
        if (s.isActive)
          StationEntry(
            s,
            distanceM: here == null
                ? null
                : distanceMeters(here.lat, here.lng, s.lat, s.lng),
          ),
    ];
    entries.sort((a, b) {
      if (here != null) {
        final byDistance = a.distanceM!.compareTo(b.distanceM!);
        if (byDistance != 0) return byDistance;
      }
      return a.station.name.toLowerCase().compareTo(
        b.station.name.toLowerCase(),
      );
    });
    emit(
      state.copyWith(
        entries: entries,
        locationKnown: here != null,
        locationResolved: _located,
        loaded: loaded ? true : state.loaded,
      ),
    );
  }

  /// Great-circle distance, rounded to whole meters.
  static int distanceMeters(
    double lat1,
    double lng1,
    double lat2,
    double lng2,
  ) {
    const r = 6371000.0;
    double rad(double d) => d * math.pi / 180;
    final dLat = rad(lat2 - lat1);
    final dLng = rad(lng2 - lng1);
    final a =
        math.pow(math.sin(dLat / 2), 2) +
        math.cos(rad(lat1)) *
            math.cos(rad(lat2)) *
            math.pow(math.sin(dLng / 2), 2);
    return (2 * r * math.asin(math.min(1, math.sqrt(a)))).round();
  }

  @override
  Future<void> close() async {
    await _sub?.cancel();
    return super.close();
  }
}
