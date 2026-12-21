import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:fpdart/fpdart.dart';
import 'package:injectable/injectable.dart';

import '../../../auth/data/datasources/auth_local_data_source.dart';
import '../../domain/entities/car.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_failure.dart';
import '../../domain/entities/fuel_transaction.dart';
import '../../domain/entities/person.dart';
import '../../domain/entities/station.dart';
import '../../domain/entities/transaction_item.dart';
import '../../domain/repositories/fuel_transactions_repository.dart';
import '../../domain/repositories/stations_repository.dart';
import '../../domain/rules/payment_status_order.dart';
import '../../domain/rules/riyadh_month.dart';
import '../datasources/fuel_local_data_source.dart';
import '../datasources/transactions_remote_data_source.dart';
import '../models/car_model.dart';
import '../models/fuel_transaction_model.dart';
import '../models/station_model.dart';
import 'table_watch.dart';

@LazySingleton(as: FuelTransactionsRepository)
class FuelTransactionsRepositoryImpl implements FuelTransactionsRepository {
  FuelTransactionsRepositoryImpl(
    this._remote,
    this._local,
    this._auth,
    this._stationsRepo,
  );

  final TransactionsRemoteDataSource _remote;
  final FuelLocalDataSource _local;
  final AuthLocalDataSource _auth;
  final StationsRepository _stationsRepo;

  static const String syncKey = 'transactions';

  @visibleForTesting
  DateTime Function() now = DateTime.now;

  static const _joined = {
    FuelTable.transactions,
    FuelTable.cars,
    FuelTable.people,
    FuelTable.stations,
  };

  // ── reads: the cache ──────────────────────────────────────────────────

  Future<String?> _me() async {
    final id = await _auth.getUserId();
    return id == null || id.isEmpty ? null : id;
  }

  /// My transactions, newest first. Rows for sessions I drove on someone
  /// else's car belong to that owner and are not in my history.
  Future<List<FuelTransaction>> _mine() async {
    final me = await _me();
    if (me == null) return const [];
    final rows = await _local.read(
      FuelTable.transactions,
      where: 'owner_id = ?',
      whereArgs: [me],
    );
    final list = [for (final r in rows) ?FuelTransactionModel.fromRow(r)];
    list.sort((a, b) {
      final byTime = b.createdAt.compareTo(a.createdAt);
      return byTime != 0 ? byTime : b.id.compareTo(a.id);
    });
    return list;
  }

  Future<Map<String, Car>> _cars() async => {
    for (final r in await _local.read(FuelTable.cars))
      r['id']! as String: CarModel.fromRow(r),
  };

  Future<Map<String, Person>> _people() async => {
    for (final r in await _local.read(FuelTable.people))
      r['id']! as String: Person(
        id: r['id']! as String,
        name: r['name'] as String?,
        avatarUrl: r['avatar_url'] as String?,
      ),
  };

  Future<Map<String, Station>> _stations() async => {
    for (final r in await _local.read(FuelTable.stations))
      r['id']! as String: StationModel.fromRow(r),
  };

  TransactionItem _join(
    FuelTransaction t,
    Map<String, Car> cars,
    Map<String, Person> people,
    Map<String, Station> stations,
  ) {
    final d = t.detail;
    final cachedDriver = people[t.driverId];
    return TransactionItem(
      transaction: t,
      car: cars[t.carId] ?? d?.car,
      // A cached person without a name is no better than the detail's.
      driver: cachedDriver?.name != null
          ? cachedDriver
          : (d?.driver ?? cachedDriver),
      station: stations[t.stationId] ?? d?.station,
    );
  }

  @override
  Stream<TransactionHistory> watchHistory([
    TransactionFilter filter = TransactionFilter.none,
  ]) => watchTables(_local, _joined, () async {
    final all = await _mine();
    final cars = await _cars();
    final people = await _people();
    final stations = await _stations();
    final me = await _me();
    final items = [for (final t in all) _join(t, cars, people, stations)];

    final drivers = <String, Person>{};
    for (final i in items) {
      final id = i.transaction.driverId;
      drivers.putIfAbsent(id, () => i.driver ?? Person(id: id));
    }
    final months = {for (final t in all) riyadhMonthOf(t.createdAt)}.toList()
      ..sort((a, b) => b.compareTo(a));
    final ownedCars =
        [
          for (final c in cars.values)
            if (c.ownerId == me && c.relation == CarRelation.owner) c,
        ]..sort(
          (a, b) => '${a.brand} ${a.model}'.compareTo('${b.brand} ${b.model}'),
        );

    return TransactionHistory(
      items: [
        for (final i in items)
          if (_matches(i.transaction, filter)) i,
      ],
      totalCount: items.length,
      cars: ownedCars,
      drivers: drivers.values.toList(),
      months: months,
    );
  });

  /// Filters combine with AND; an empty status set means "any status".
  static bool _matches(FuelTransaction t, TransactionFilter f) {
    if (f.carId != null && t.carId != f.carId) return false;
    if (f.driverId != null && t.driverId != f.driverId) return false;
    if (f.month != null && !inRiyadhMonth(t.createdAt, f.month!)) return false;
    if (f.statuses.isNotEmpty && !f.statuses.contains(t.status)) return false;
    return true;
  }

  @override
  Stream<MonthlyTotals> watchMonthlyTotals() =>
      watchTable(_local, FuelTable.transactions, () async {
        final month = riyadhMonthOf(now());
        var spent = 0;
        var liters = 0;
        for (final t in await _mine()) {
          if (t.status == PaymentStatus.completed &&
              inRiyadhMonth(t.createdAt, month)) {
            spent += t.amountHalalas;
            liters += t.litersMl;
          }
        }
        return MonthlyTotals(spentHalalas: spent, litersMl: liters);
      });

  @override
  Stream<TransactionItem?> watchTransaction(String id) =>
      watchTables(_local, _joined, () async {
        final rows = await _local.read(
          FuelTable.transactions,
          where: 'id = ?',
          whereArgs: [id],
        );
        if (rows.isEmpty) return null;
        final t = FuelTransactionModel.fromRow(rows.first);
        if (t == null) return null;
        return _join(t, await _cars(), await _people(), await _stations());
      });

  // ── refresh ───────────────────────────────────────────────────────────

  @override
  Future<Either<FuelFailure, Unit>> refresh() => _guard(() async {
    final me = await _me();
    if (me == null) {
      throw const FuelFailure(FuelErrorCode.forbidden, message: 'no user');
    }
    // `GET /ciro-fuel-transactions/me`: only the fuel I paid for as owner.
    final incoming = [
      for (final j in await _remote.mine()) ?FuelTransactionModel.fromJson(j),
    ];
    final old = {
      for (final r in await _local.read(
        FuelTable.transactions,
        where: 'owner_id = ?',
        whereArgs: [me],
      ))
        r['id']! as String: r,
    };
    final rows = [for (final t in incoming) _merge(t, old[t.id])];
    await _local.replace(
      FuelTable.transactions,
      rows,
      where: 'owner_id = ?',
      whereArgs: [me],
    );
    await _local.markSynced(syncKey);
    await _fillStationNames(incoming);
    return unit;
  });

  /// Rows name their station by id only: fetch the stations when one is not
  /// cached yet. Best effort, a failure here never fails the refresh.
  Future<void> _fillStationNames(List<FuelTransaction> list) async {
    final cached = {
      for (final r in await _local.read(FuelTable.stations)) r['id']! as String,
    };
    if (list.every((t) => cached.contains(t.stationId))) return;
    await _stationsRepo.refreshStations();
  }

  /// A status never moves backward (constitution II): when the cache holds a
  /// later one, the cached row stays. A cached detail is kept.
  Map<String, Object?> _merge(
    FuelTransaction incoming,
    Map<String, Object?>? old,
  ) {
    if (old == null) return FuelTransactionModel.toRow(incoming);
    final cached = FuelTransactionModel.fromRow(old);
    if (cached != null &&
        !canReplacePaymentStatus(cached.status, incoming.status)) {
      return Map<String, Object?>.of(old);
    }
    return {
      ...FuelTransactionModel.toRow(incoming),
      'detail_json': old['detail_json'],
    };
  }

  @override
  Future<Either<FuelFailure, FuelTransaction>> refreshTransaction(
    String id,
  ) => _guard(() async {
    final json = await _remote.transaction(id);
    final t = json == null ? null : FuelTransactionModel.fromDetailJson(json);
    if (json == null || t == null) {
      throw const FuelFailure(FuelErrorCode.notFound);
    }
    final rows = await _local.read(
      FuelTable.transactions,
      where: 'id = ?',
      whereArgs: [id],
    );
    final cached = rows.isEmpty
        ? null
        : FuelTransactionModel.fromRow(rows.first);
    if (cached != null && !canReplacePaymentStatus(cached.status, t.status)) {
      // The cache is ahead: keep its status, add the detail.
      await _local.upsert(FuelTable.transactions, [
        {...rows.first, if (t.detail != null) 'detail_json': jsonEncode(json)},
      ]);
      return cached;
    }
    await _local.upsert(FuelTable.transactions, [
      FuelTransactionModel.toRow(t, detailJson: t.detail == null ? null : json),
    ]);
    final driver = t.detail?.driver;
    if (driver != null && driver.name != null) {
      await _local.upsert(FuelTable.people, [
        {
          'id': driver.id,
          'name': driver.name,
          'avatar_url': driver.avatarUrl,
          'synced_at': DateTime.now().millisecondsSinceEpoch,
        },
      ]);
    }
    return t;
  });

  @override
  Future<DateTime?> lastSyncedAt() => _local.lastSyncedAt(syncKey);

  Future<Either<FuelFailure, T>> _guard<T>(Future<T> Function() body) async {
    try {
      return right(await body());
    } on FuelFailure catch (f) {
      return left(f);
    }
  }
}
