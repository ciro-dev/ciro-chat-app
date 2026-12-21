import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../data/realtime/fuel_event_bus.dart';
import '../../domain/entities/car.dart';
import '../../domain/entities/driver_invitation.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_failure.dart';
import '../../domain/entities/fuel_session.dart';
import '../../domain/entities/fuel_transaction.dart';
import '../../domain/entities/home_side.dart';
import '../../domain/entities/person.dart';
import '../../domain/entities/transaction_item.dart';
import '../../domain/repositories/cars_repository.dart';
import '../../domain/repositories/drivers_repository.dart';
import '../../domain/repositories/fuel_preferences_repository.dart';
import '../../domain/repositories/fuel_session_repository.dart';
import '../../domain/repositories/fuel_transactions_repository.dart';
import 'fuel_session_cubit.dart';

export '../../domain/entities/home_side.dart';

/// Fuel home: Start fueling, the "continue your session" banner (FR-056) and
/// the owner's cars (FR-060). The cars come from the cache stream; a refresh
/// only writes the cache (constitution III).
class FuelHomeState extends Equatable {
  const FuelHomeState({
    this.active,
    this.loading = true,
    this.cars = const [],
    this.carsLoaded = false,
    this.carsError,
    this.carsSyncedAt,
    this.drivingCars = const [],
    this.pendingInvitations = 0,
    this.sentPending = 0,
    this.monthly = const MonthlyTotals(),
    this.recent = const [],
    this.unpaid = const [],
    this.people = const {},
    this.pickedSide,
  });

  /// The open, unexpired session, or `null`.
  final StartedSession? active;
  final bool loading;

  /// Cars this user owns, from the cache.
  final List<Car> cars;

  /// True once the cache has answered once (an empty list is then "no cars").
  final bool carsLoaded;

  /// Why the last refresh failed. [FuelErrorCode.offline] shows the cache
  /// with "last updated"; anything else shows Retry.
  final FuelErrorCode? carsError;
  final DateTime? carsSyncedAt;

  /// Cars I drive for someone else (FR-075).
  final List<Car> drivingCars;

  /// Invitations waiting for my answer.
  final int pendingInvitations;

  /// Invitations I sent that nobody answered yet.
  final int sentPending;

  /// This month's completed payments (FR-083).
  final MonthlyTotals monthly;

  /// The 3 newest transactions (FR-083).
  final List<TransactionItem> recent;

  /// Fuelings whose payment failed (FR-055), newest first: the last
  /// [FuelHomeCubit.unpaidWindow], not dismissed.
  final List<TransactionItem> unpaid;

  /// Names and photos of the people seen so far, by id (the drivers row).
  final Map<String, Person> people;

  /// The side the user picked last (FR-002), or `null` before any pick.
  /// [side] is what shows.
  final FuelHomeSide? pickedSide;

  /// Driver content applies: a car I drive or an invitation waiting (FR-002).
  bool get hasDriverSide => drivingCars.isNotEmpty || pendingInvitations > 0;

  /// Owner content applies: a car I own, or nothing to drive either (the
  /// owner side then shows the empty state with **Add car**, FR-005).
  bool get hasOwnerSide => cars.isNotEmpty || !hasDriverSide;

  /// The Owner / Driver switch shows only when both sides apply.
  bool get showSideSwitch => hasOwnerSide && hasDriverSide;

  /// The side on screen: the picked one while it still applies, else the
  /// owner side first.
  FuelHomeSide get side {
    final picked = pickedSide;
    if (picked == FuelHomeSide.driver && hasDriverSide)
      return FuelHomeSide.driver;
    if (picked == FuelHomeSide.owner && hasOwnerSide) return FuelHomeSide.owner;
    return hasOwnerSide ? FuelHomeSide.owner : FuelHomeSide.driver;
  }

  /// Distinct drivers across my cars (the owner's drivers row, FR-060).
  int get driversCount => driverIds.length;

  /// My cars' drivers, in the order the cars list them.
  List<String> get driverIds => {for (final c in cars) ...c.driverIds}.toList();

  /// The ownership categories of my cars that [driverId] drives (D-6).
  List<OwnershipCategory> categoriesOf(String driverId) => [
    for (final cat in OwnershipCategory.values)
      if (cars.any(
        (c) => c.ownershipCategory == cat && c.driverIds.contains(driverId),
      ))
        cat,
  ];

  bool get offline => carsError == FuelErrorCode.offline;

  FuelHomeState copyWith({
    StartedSession? active,
    bool clearActive = false,
    bool? loading,
    List<Car>? cars,
    bool? carsLoaded,
    FuelErrorCode? carsError,
    bool clearCarsError = false,
    DateTime? carsSyncedAt,
    List<Car>? drivingCars,
    int? pendingInvitations,
    int? sentPending,
    MonthlyTotals? monthly,
    List<TransactionItem>? recent,
    List<TransactionItem>? unpaid,
    Map<String, Person>? people,
    FuelHomeSide? pickedSide,
  }) => FuelHomeState(
    active: clearActive ? null : (active ?? this.active),
    loading: loading ?? this.loading,
    cars: cars ?? this.cars,
    carsLoaded: carsLoaded ?? this.carsLoaded,
    carsError: clearCarsError ? null : (carsError ?? this.carsError),
    carsSyncedAt: carsSyncedAt ?? this.carsSyncedAt,
    drivingCars: drivingCars ?? this.drivingCars,
    pendingInvitations: pendingInvitations ?? this.pendingInvitations,
    sentPending: sentPending ?? this.sentPending,
    monthly: monthly ?? this.monthly,
    recent: recent ?? this.recent,
    unpaid: unpaid ?? this.unpaid,
    people: people ?? this.people,
    pickedSide: pickedSide ?? this.pickedSide,
  );

  @override
  List<Object?> get props => [
    active,
    loading,
    cars,
    carsLoaded,
    carsError,
    carsSyncedAt,
    drivingCars,
    pendingInvitations,
    sentPending,
    monthly,
    recent,
    unpaid,
    people,
    pickedSide,
  ];
}

@injectable
class FuelHomeCubit extends Cubit<FuelHomeState> {
  FuelHomeCubit(
    this._repository,
    this._cars,
    this._drivers,
    this._transactions,
    this._events,
    this._preferences,
  ) : super(const FuelHomeState());

  final FuelSessionRepository _repository;
  final CarsRepository _cars;
  final DriversRepository _drivers;
  final FuelTransactionsRepository _transactions;
  final FuelEventBus _events;
  final FuelPreferencesRepository _preferences;
  StreamSubscription<void>? _eventsSub;
  TransactionHistory _history = const TransactionHistory();
  final Set<String> _dismissed = {};

  /// How long a failed-for-balance fueling stays on the banner.
  static const unpaidWindow = Duration(days: 7);
  StreamSubscription<MonthlyTotals>? _totalsSub;
  StreamSubscription<TransactionHistory>? _recentSub;
  StreamSubscription<List<Car>>? _carsSub;
  StreamSubscription<List<Car>>? _drivingSub;
  StreamSubscription<List<DriverInvitation>>? _receivedSub;
  StreamSubscription<List<DriverInvitation>>? _sentSub;
  StreamSubscription<Map<String, Person>>? _peopleSub;

  @visibleForTesting
  DateTime Function() now = DateTime.now;

  /// The cache first, so the banner and the cars are there at once; then B-13
  /// for a session started on another phone and the cars from the server.
  Future<void> load() async {
    if (state.pickedSide == null) {
      unawaited(
        _preferences.homeSide().then((side) {
          // A pick made while this was reading wins.
          if (side != null && !isClosed && state.pickedSide == null) {
            emit(state.copyWith(pickedSide: side));
          }
        }),
      );
    }
    _carsSub ??= _cars.watchOwnedCars().listen((cars) {
      if (!isClosed) emit(state.copyWith(cars: cars, carsLoaded: true));
    });
    _drivingSub ??= _cars.watchDrivingCars().listen((cars) {
      if (!isClosed) emit(state.copyWith(drivingCars: cars));
    });
    _receivedSub ??= _drivers.watchReceived().listen((list) {
      if (!isClosed) {
        emit(
          state.copyWith(
            pendingInvitations: list
                .where((i) => i.status == InvitationStatus.sent)
                .length,
          ),
        );
      }
    });
    _sentSub ??= _drivers.watchSent().listen((list) {
      if (!isClosed) {
        emit(
          state.copyWith(
            sentPending: list
                .where((i) => i.status == InvitationStatus.sent)
                .length,
          ),
        );
      }
    });
    _peopleSub ??= _drivers.watchPeople().listen((people) {
      if (!isClosed) emit(state.copyWith(people: people));
    });
    _totalsSub ??= _transactions.watchMonthlyTotals().listen((t) {
      if (!isClosed) emit(state.copyWith(monthly: t));
    });
    _recentSub ??= _transactions.watchHistory().listen((h) {
      _history = h;
      _emitHistory();
    });
    // A push means the server changed: refresh, never write from the payload.
    _eventsSub ??= _events.changed.listen((_) {
      if (!isClosed) unawaited(refreshCars());
    });
    final cached = await _repository.cachedActive();
    if (isClosed) return;
    _emitActive(cached, loading: true);
    unawaited(refreshCars());
    await _repository.restoreActive();
    if (isClosed) return;
    _emitActive(await _repository.cachedActive(), loading: false);
  }

  void _emitHistory() {
    if (isClosed) return;
    final since = now().subtract(unpaidWindow);
    emit(
      state.copyWith(
        recent: _history.items.take(3).toList(),
        unpaid: [
          for (final i in _history.items)
            // Any failed payment: the reason is on the admin response only
            // (API.md §10), so the banner doesn't name one.
            if (i.transaction.status == PaymentStatus.failed &&
                i.transaction.createdAt.isAfter(since) &&
                !_dismissed.contains(i.transaction.id))
              i,
        ],
      ),
    );
  }

  /// Shows [side] and remembers it on this phone for the next visit (FR-002).
  void selectSide(FuelHomeSide side) {
    if (isClosed) return;
    emit(state.copyWith(pickedSide: side));
    unawaited(_preferences.saveHomeSide(side));
  }

  /// Hides the banner for what it shows now; a later failure brings it back.
  void dismissUnpaid() {
    _dismissed.addAll(state.unpaid.map((i) => i.transaction.id));
    _emitHistory();
  }

  void _emitActive(StartedSession? s, {required bool loading}) {
    final usable = _usable(s);
    emit(
      usable == null
          ? state.copyWith(clearActive: true, loading: loading)
          : state.copyWith(active: usable, loading: loading),
    );
  }

  Future<void> refreshCars() async {
    // The cars I drive and my invitations are best-effort: their failure
    // never replaces the owner's list with an error.
    unawaited(_cars.refreshDrivingCars());
    unawaited(_drivers.refreshInvitations());
    unawaited(_transactions.refresh());
    final result = await _cars.refreshOwnedCars();
    if (isClosed) return;
    final synced = await _cars.lastSyncedAt();
    if (isClosed) return;
    result.fold(
      (f) => emit(
        state.copyWith(
          carsError: f.code,
          carsLoaded: true,
          carsSyncedAt: synced,
        ),
      ),
      (_) => emit(
        state.copyWith(
          clearCarsError: true,
          carsLoaded: true,
          carsSyncedAt: synced,
        ),
      ),
    );
  }

  StartedSession? _usable(StartedSession? s) {
    if (s == null || !s.session.isOpen) return null;
    final expires = s.session.updatedAt.add(FuelSessionCubit.sessionTtl);
    return expires.isAfter(now()) ? s : null;
  }

  @override
  Future<void> close() async {
    await _totalsSub?.cancel();
    await _recentSub?.cancel();
    await _eventsSub?.cancel();
    await _carsSub?.cancel();
    await _drivingSub?.cancel();
    await _receivedSub?.cancel();
    await _sentSub?.cancel();
    await _peopleSub?.cancel();
    return super.close();
  }
}
