import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../domain/entities/car.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_failure.dart';
import '../../domain/entities/fuel_session.dart';
import '../../domain/repositories/cars_repository.dart';
import '../../domain/repositories/fuel_session_repository.dart';
import '../../domain/repositories/stations_repository.dart';
import '../../domain/rules/car_qr_payload.dart';
import '../../domain/rules/wallet_cover.dart';
import '../../domain/services/car_tag_reader.dart';
import '../../domain/services/current_position_reader.dart';

enum LocationProblem { denied, deniedForever, serviceOff, timeout }

/// A hint that the wallet may not cover a full tank (FR-016, a MAY).
class LowBalanceHint extends Equatable {
  const LowBalanceHint({this.balanceHalalas});

  /// Shown for the owner's own car; `null` for a driver (the balance is the
  /// owner's and is never returned, B-15).
  final int? balanceHalalas;

  @override
  List<Object?> get props => [balanceHalalas];
}

sealed class FuelStartState extends Equatable {
  const FuelStartState();

  @override
  List<Object?> get props => const [];
}

/// Asking the phone whether NFC is on.
final class StartChecking extends FuelStartState {
  const StartChecking();
}

final class StartReady extends FuelStartState {
  const StartReady(this.availability, {this.assignedCar});

  final TagAvailability availability;

  /// The driver's only fuelable car, shown before the tap (PU-013, R42);
  /// `null` with none or more than one. The tag still decides the car.
  final Car? assignedCar;

  @override
  List<Object?> get props => [availability, assignedCar];
}

/// Waiting for the driver to tap the car tag.
final class StartReadingTag extends FuelStartState {
  const StartReadingTag();
}

final class StartLocating extends FuelStartState {
  const StartLocating();
}

final class StartStarting extends FuelStartState {
  const StartStarting();
}

final class StartLocationProblem extends FuelStartState {
  const StartLocationProblem(this.problem);

  final LocationProblem problem;

  @override
  List<Object?> get props => [problem];
}

final class StartError extends FuelStartState {
  const StartError(this.code);

  final FuelErrorCode code;

  @override
  List<Object?> get props => [code];
}

/// The scanned QR code is not a Ciro Fuel car code; nothing was sent.
final class StartQrNotCiro extends FuelStartState {
  const StartQrNotCiro();
}

final class StartStarted extends FuelStartState {
  const StartStarted(this.started, {this.hint});

  final StartedSession started;
  final LowBalanceHint? hint;

  @override
  List<Object?> get props => [started, hint];
}

/// Step 1: tap the tag or scan the car QR code, then start the session.
/// Reuse of family_allowance is presentation-only: the balance comes in through
/// [setOwnerBalance].
@injectable
class FuelStartCubit extends Cubit<FuelStartState> {
  FuelStartCubit(
    this._tags,
    this._position,
    this._sessions,
    this._stations,
    this._cars,
  ) : super(const StartChecking());

  final CarTagReader _tags;
  final CurrentPositionReader _position;
  final FuelSessionRepository _sessions;
  final StationsRepository _stations;
  final CarsRepository _cars;

  TagAvailability _availability = TagAvailability.unsupported;
  int? _balanceHalalas;
  bool _busy = false;
  Car? _assignedCar;

  /// The owner's wallet balance in halalas, or `null` when not known.
  void setOwnerBalance(int? halalas) => _balanceHalalas = halalas;

  Future<void> init() async {
    final (availability, assigned) = await (
      _tags.availability(),
      _findAssignedCar(),
    ).wait;
    _availability = availability;
    _assignedCar = assigned;
    // A tap may have started, or the session opened, while this ran: only
    // the start choices are refreshed.
    if (!isClosed && _showsChoices) emit(_ready());
  }

  StartReady _ready() => StartReady(_availability, assignedCar: _assignedCar);

  /// The states a fresh NFC check may replace: the start choices, and the
  /// location explanation the driver may fix in Settings.
  bool get _showsChoices => switch (state) {
    StartChecking() || StartReady() || StartLocationProblem() => true,
    _ => false,
  };

  /// The cached cars, owned and driven: the one active car with a tag, or
  /// `null`. A cache that fails or stays silent gives `null`.
  Future<Car?> _findAssignedCar() async {
    Future<List<Car>> firstOf(Stream<List<Car>> Function() watch) async {
      try {
        return await watch().first.timeout(const Duration(seconds: 2));
      } catch (e) {
        return const [];
      }
    }

    final (owned, driven) = await (
      firstOf(_cars.watchOwnedCars),
      firstOf(_cars.watchDrivingCars),
    ).wait;
    final byId = <String, Car>{
      for (final c in [...owned, ...driven])
        if (c.isActive && c.hasTag) c.id: c,
    };
    return byId.length == 1 ? byId.values.single : null;
  }

  /// Re-checks NFC when the app comes back (from Settings). On iPhone the NFC
  /// sheet itself makes the app inactive and then resumed, often after the
  /// tap already opened the session: that session must stay on screen, so
  /// nothing but the start choices is ever refreshed.
  Future<void> recheck() async {
    if (_busy || !_showsChoices) return;
    await init();
  }

  Future<void> startWithTag() async {
    if (_busy) return;
    _busy = true;
    try {
      emit(const StartReadingTag());
      final id = await _tags.readTagId();
      if (isClosed) return;
      if (id == null) {
        // A cancel or timeout is not an error.
        emit(_ready());
        return;
      }
      await _begin(id);
    } finally {
      _busy = false;
    }
  }

  Future<void> startWithQr(String payload) async {
    if (_busy) return;
    final id = parseCarQrPayload(payload);
    if (id == null) {
      emit(const StartQrNotCiro());
      return;
    }
    _busy = true;
    try {
      await _begin(id);
    } finally {
      _busy = false;
    }
  }

  Future<void> _begin(String tagId) async {
    emit(const StartLocating());
    final pos = await _position.currentPosition();
    if (isClosed) return;
    switch (pos) {
      case PositionGranted(:final lat, :final lng):
        emit(const StartStarting());
        final result = await _sessions.start(tagId: tagId, lat: lat, lng: lng);
        if (isClosed) return;
        final started = result.match<StartedSession?>((f) {
          emit(StartError(f.code));
          return null;
        }, (s) => s);
        if (started != null)
          emit(StartStarted(started, hint: await _hintFor(started)));
      case PositionDenied():
        emit(const StartLocationProblem(LocationProblem.denied));
      case PositionDeniedForever():
        emit(const StartLocationProblem(LocationProblem.deniedForever));
      case PositionServiceOff():
        emit(const StartLocationProblem(LocationProblem.serviceOff));
      case PositionTimeout():
        emit(const StartLocationProblem(LocationProblem.timeout));
    }
  }

  Future<LowBalanceHint?> _hintFor(StartedSession s) async {
    final car = s.car;
    final ownsCar = car != null && car.ownerId == s.session.driverId;
    if (!ownsCar) {
      // A driver: the server says so (B-15); absent means no hint.
      return s.session.ownerWalletCoversFullTank
          ? null
          : const LowBalanceHint();
    }
    final balance = _balanceHalalas;
    final fuel = car.fuelType;
    final tank = car.tankCapacityMl;
    if (balance == null || fuel == null || tank == null) return null;
    final price = await _publishedPrice(fuel);
    if (price == null) return null;
    return coversFullTank(balance, tank, price)
        ? null
        : LowBalanceHint(balanceHalalas: balance);
  }

  Future<int?> _publishedPrice(FuelType fuel) async {
    try {
      final fresh = await _stations.refreshPrices();
      final fromNet = fresh.toNullable();
      if (fromNet != null) return fromNet.priceMilli[fuel];
      final cached = await _stations.watchPrices().first.timeout(
        const Duration(seconds: 2),
      );
      return cached?.priceMilli[fuel];
    } catch (e) {
      debugPrint('[FuelStartCubit] price for the hint: $e');
      return null;
    }
  }

  /// Back to the start choices (after an error).
  void reset() {
    if (!isClosed) emit(_ready());
  }

  Future<void> onAppPaused() => _tags.stop();

  @override
  Future<void> close() async {
    await _tags.stop();
    return super.close();
  }
}
