import 'dart:async';

import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_prices.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_transaction.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/person.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/station.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/transaction_item.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/repositories/fuel_transactions_repository.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/repositories/stations_repository.dart';
import 'package:fpdart/fpdart.dart';

/// A [FuelTransactionsRepository] backed by stream controllers. Filters are
/// recorded so a test can check what the cubit asked for; the pushed history
/// is returned as is.
class FakeTransactionsRepository implements FuelTransactionsRepository {
  final history = StreamController<TransactionHistory>.broadcast();
  final totals = StreamController<MonthlyTotals>.broadcast();
  final one = StreamController<TransactionItem?>.broadcast();

  FuelFailure? failure;
  FuelFailure? detailFailure;
  DateTime? syncedAt;
  final filters = <TransactionFilter>[];
  final calls = <String>[];

  @override
  Stream<TransactionHistory> watchHistory([
    TransactionFilter filter = TransactionFilter.none,
  ]) {
    filters.add(filter);
    return history.stream;
  }

  @override
  Stream<MonthlyTotals> watchMonthlyTotals() => totals.stream;

  @override
  Stream<TransactionItem?> watchTransaction(String id) => one.stream;

  @override
  Future<Either<FuelFailure, Unit>> refresh() async {
    calls.add('refresh');
    return failure == null ? right(unit) : left(failure!);
  }

  @override
  Future<Either<FuelFailure, FuelTransaction>> refreshTransaction(
    String id,
  ) async {
    calls.add('refreshOne:$id');
    return detailFailure == null ? right(tx(id: id)) : left(detailFailure!);
  }

  @override
  Future<DateTime?> lastSyncedAt() async => syncedAt;

  Future<void> close() async {
    await history.close();
    await totals.close();
    await one.close();
  }
}

/// A [StationsRepository] backed by stream controllers.
class FakeStationsRepository implements StationsRepository {
  final stations = StreamController<List<Station>>.broadcast();
  final prices = StreamController<FuelPrices?>.broadcast();

  FuelFailure? stationsFailure;
  FuelFailure? pricesFailure;
  final synced = <String, DateTime>{};
  final calls = <String>[];

  @override
  Stream<List<Station>> watchStations() => stations.stream;

  @override
  Stream<FuelPrices?> watchPrices() => prices.stream;

  @override
  Future<Either<FuelFailure, List<Station>>> refreshStations() async {
    calls.add('refreshStations');
    return stationsFailure == null
        ? right(<Station>[])
        : left(stationsFailure!);
  }

  @override
  Future<Either<FuelFailure, FuelPrices>> refreshPrices() async {
    calls.add('refreshPrices');
    return pricesFailure == null
        ? right(FuelPrices(priceMilli: const {}, updatedAt: DateTime.utc(2026)))
        : left(pricesFailure!);
  }

  @override
  Future<Either<FuelFailure, Station>> getStation(String id) async =>
      left(const FuelFailure(FuelErrorCode.notFound));

  @override
  Future<DateTime?> lastSyncedAt(String collection) async => synced[collection];

  Future<void> close() async {
    await stations.close();
    await prices.close();
  }
}

FuelTransaction tx({
  String id = 't1',
  String carId = 'c1',
  String driverId = 'd1',
  PaymentStatus status = PaymentStatus.completed,
  PaymentFailureReason? reason,
  int amount = 10420,
  int liters = 44720,
  DateTime? at,
  FuelTransactionDetail? detail,
}) => FuelTransaction(
  id: id,
  ownerId: 'o1',
  carId: carId,
  driverId: driverId,
  stationId: 'st1',
  verificationId: 'v-$id',
  fuelType: FuelType.gasoline95,
  amountHalalas: amount,
  litersMl: liters,
  status: status,
  failureReason: reason,
  createdAt: at ?? DateTime.utc(2026, 5, 10, 8),
  updatedAt: at ?? DateTime.utc(2026, 5, 10, 8),
  detail: detail,
);

Car aCar({String id = 'c1'}) => Car(
  id: id,
  ownerId: 'o1',
  relation: CarRelation.owner,
  brand: 'Toyota',
  model: 'Camry',
  licensePlate: 'ABD1234',
  vehicleCategory: VehicleCategory.sedan,
  updatedAt: DateTime.utc(2026, 5),
);

TransactionItem item({
  FuelTransaction? t,
  bool withNames = true,
  String? driverName = 'Sara',
}) => TransactionItem(
  transaction: t ?? tx(),
  car: withNames ? aCar() : null,
  driver: withNames && driverName != null
      ? Person(id: 'd1', name: driverName)
      : null,
  station: withNames
      ? const Station(
          id: 'st1',
          name: 'Ciro Station Olaya',
          address: 'Olaya St',
          lat: 24.7,
          lng: 46.7,
          fuelTypes: {FuelType.gasoline95},
          isActive: true,
        )
      : null,
);
