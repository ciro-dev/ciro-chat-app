import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../domain/entities/car.dart';
import '../../domain/entities/driver_invitation.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_failure.dart';
import '../../domain/entities/fuel_transaction.dart';
import '../../domain/entities/person.dart';
import '../../domain/entities/transaction_item.dart';
import '../../domain/repositories/cars_repository.dart';
import '../../domain/repositories/drivers_repository.dart';
import '../../domain/repositories/fuel_transactions_repository.dart';

/// A driver of this car, as the owner sees them (FR-071).
class DriverEntry extends Equatable {
  const DriverEntry({required this.person, this.categories = const []});

  final Person person;

  /// The categories of the owner's cars this person drives (design D-6).
  final List<OwnershipCategory> categories;

  @override
  List<Object?> get props => [person, categories];
}

class CarDetailState extends Equatable {
  const CarDetailState({
    this.car,
    this.loaded = false,
    this.busy = false,
    this.error,
    this.deleted = false,
    this.drivers = const [],
    this.invitations = const [],
    this.removingId,
    this.recent = const [],
    this.unpaired = false,
  });

  final Car? car;

  /// The owner just unpaired the tag (FR-069): the page says so once.
  final bool unpaired;

  /// The cache has answered once.
  final bool loaded;

  /// A change or delete is on its way to the server.
  final bool busy;
  final FuelErrorCode? error;
  final bool deleted;

  /// People who drive this car (owner view).
  final List<DriverEntry> drivers;

  /// Invitations for this car that are still open or were rejected.
  final List<DriverInvitation> invitations;

  /// The driver being removed right now.
  final String? removingId;

  /// The newest transactions of this car (owner view, FR-067).
  final List<TransactionItem> recent;

  /// Edit and Delete are the owner's; a driver sees the car read-only (FR-068).
  bool get isOwner => car?.relation == CarRelation.owner;

  CarDetailState copyWith({
    Car? car,
    bool clearCar = false,
    bool? loaded,
    bool? busy,
    FuelErrorCode? error,
    bool clearError = false,
    bool? deleted,
    List<DriverEntry>? drivers,
    List<DriverInvitation>? invitations,
    String? removingId,
    bool clearRemoving = false,
    List<TransactionItem>? recent,
    bool? unpaired,
  }) => CarDetailState(
    car: clearCar ? null : (car ?? this.car),
    loaded: loaded ?? this.loaded,
    busy: busy ?? this.busy,
    error: clearError ? null : (error ?? this.error),
    deleted: deleted ?? this.deleted,
    drivers: drivers ?? this.drivers,
    invitations: invitations ?? this.invitations,
    removingId: clearRemoving ? null : (removingId ?? this.removingId),
    recent: recent ?? this.recent,
    unpaired: unpaired ?? this.unpaired,
  );

  @override
  List<Object?> get props => [
    car,
    loaded,
    busy,
    error,
    deleted,
    drivers,
    invitations,
    removingId,
    recent,
    unpaired,
  ];
}

/// One car. The screen follows the cache; a refresh only writes it.
@injectable
class CarDetailCubit extends Cubit<CarDetailState> {
  CarDetailCubit(this._cars, this._drivers, this._transactions)
    : super(const CarDetailState());

  final CarsRepository _cars;
  final DriversRepository _drivers;
  final FuelTransactionsRepository _transactions;
  StreamSubscription<TransactionHistory>? _recentSub;
  StreamSubscription<Car?>? _sub;
  StreamSubscription<List<DriverInvitation>>? _sentSub;
  StreamSubscription<Map<String, Person>>? _peopleSub;
  StreamSubscription<List<Car>>? _ownedSub;
  String? _id;
  List<DriverInvitation> _sent = const [];
  Map<String, Person> _people = const {};
  List<Car> _owned = const [];

  Future<void> open(String id) async {
    _id = id;
    await _sub?.cancel();
    _sub = _cars.watchCar(id).listen((car) {
      if (isClosed) return;
      emit(
        car == null && state.deleted
            ? state.copyWith(loaded: true)
            : state.copyWith(
                car: car,
                clearCar: car == null,
                loaded: true,
                clearError: car != null,
              ),
      );
      _recomputeDrivers();
    });
    await _recentSub?.cancel();
    _recentSub = _transactions
        .watchHistory(TransactionFilter(carId: id))
        .listen((h) {
          if (!isClosed) emit(state.copyWith(recent: h.items.take(3).toList()));
        });
    _sentSub = _drivers.watchSent().listen((list) {
      _sent = list;
      _recomputeDrivers();
    });
    _peopleSub = _drivers.watchPeople().listen((people) {
      _people = people;
      _recomputeDrivers();
    });
    _ownedSub = _cars.watchOwnedCars().listen((cars) {
      _owned = cars;
      _recomputeDrivers();
    });
    await refresh();
  }

  /// Drivers come from the car, their names from the people cache, and the
  /// invitations from the sent list; an accepted invitation shows as the
  /// driver, so only open and rejected ones are listed.
  void _recomputeDrivers() {
    final car = state.car;
    if (isClosed || car == null || car.relation != CarRelation.owner) return;
    final entries = [
      for (final id in car.driverIds)
        DriverEntry(
          person: _people[id] ?? Person(id: id),
          categories: {
            for (final c in _owned)
              if (c.driverIds.contains(id) && c.ownershipCategory != null)
                c.ownershipCategory!,
          }.toList(),
        ),
    ];
    final invites = [
      for (final i in _sent)
        if (i.carId == car.id && i.status != InvitationStatus.accepted) i,
    ];
    emit(state.copyWith(drivers: entries, invitations: invites));
  }

  Future<void> refresh() async {
    final id = _id;
    if (id == null) return;
    final result = await _cars.refreshCar(id);
    if (isClosed) return;
    if (state.isOwner) {
      // Best effort: the invitations only add names and statuses.
      unawaited(_drivers.refreshInvitations());
      unawaited(_transactions.refresh());
    }
    result.fold((f) {
      // A failed refresh keeps the cached car on screen.
      if (state.car == null) emit(state.copyWith(error: f.code));
    }, (_) => emit(state.copyWith(clearError: true)));
  }

  Future<void> changeCategory(OwnershipCategory category) async {
    final car = state.car;
    if (car == null || state.busy || car.ownershipCategory == category) return;
    emit(state.copyWith(busy: true, clearError: true));
    final result = await _cars.changeCategory(car, category);
    if (isClosed) return;
    result.fold(
      (f) => emit(state.copyWith(busy: false, error: f.code)),
      (_) => emit(state.copyWith(busy: false)),
    );
  }

  /// Called after the owner confirms the dialog.
  Future<void> delete() async {
    final car = state.car;
    if (car == null || state.busy) return;
    emit(state.copyWith(busy: true, clearError: true));
    final result = await _cars.deleteCar(car.id);
    if (isClosed) return;
    result.fold(
      (f) => emit(state.copyWith(busy: false, error: f.code)),
      (_) => emit(state.copyWith(busy: false, deleted: true)),
    );
  }

  /// Called after the owner confirms the dialog. Online only (FR-006); the
  /// cache follows the server's answer.
  Future<void> unpairTag() async {
    final car = state.car;
    if (car == null || state.busy || !state.isOwner || !car.hasTag) return;
    emit(state.copyWith(busy: true, clearError: true, unpaired: false));
    final result = await _cars.unpairTag(car.id);
    if (isClosed) return;
    result.fold(
      (f) => emit(state.copyWith(busy: false, error: f.code)),
      (_) => emit(state.copyWith(busy: false, unpaired: true)),
    );
  }

  /// Called after the owner confirms the dialog.
  Future<void> removeDriver(String driverId) async {
    final car = state.car;
    if (car == null || state.removingId != null) return;
    emit(state.copyWith(removingId: driverId, clearError: true));
    final result = await _drivers.removeDriver(
      carId: car.id,
      driverId: driverId,
    );
    if (isClosed) return;
    result.fold(
      (f) => emit(state.copyWith(clearRemoving: true, error: f.code)),
      (_) => emit(state.copyWith(clearRemoving: true)),
    );
  }

  /// The owner withdraws an open invitation.
  Future<void> cancelInvitation(String invitationId) async {
    final result = await _drivers.cancel(invitationId);
    if (isClosed) return;
    result.fold((f) => emit(state.copyWith(error: f.code)), (_) {});
  }

  @override
  Future<void> close() async {
    await _sentSub?.cancel();
    await _peopleSub?.cancel();
    await _ownedSub?.cancel();
    await _recentSub?.cancel();
    await _sub?.cancel();
    return super.close();
  }
}
