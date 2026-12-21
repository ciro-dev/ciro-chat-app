import 'package:flutter/foundation.dart';
import 'package:fpdart/fpdart.dart';
import 'package:injectable/injectable.dart';

import '../../../auth/data/datasources/auth_local_data_source.dart';
import '../../domain/entities/car.dart';
import '../../domain/entities/car_draft.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_failure.dart';
import '../../domain/repositories/cars_repository.dart';
import '../../domain/rules/car_input_rules.dart';
import '../../domain/rules/plate_rules.dart';
import '../datasources/cars_remote_data_source.dart';
import '../datasources/fuel_local_data_source.dart';
import '../models/car_model.dart';
import '../models/car_ownership_model.dart';
import '../models/fuel_enum_codec.dart';
import 'table_watch.dart';

@LazySingleton(as: CarsRepository)
class CarsRepositoryImpl implements CarsRepository {
  CarsRepositoryImpl(this._remote, this._local, this._auth);

  final CarsRemoteDataSource _remote;
  final FuelLocalDataSource _local;
  final AuthLocalDataSource _auth;

  static const String syncKey = 'cars_owner';
  static const String drivingSyncKey = 'cars_driving';

  // ── reads: the cache ──────────────────────────────────────────────────

  @override
  Stream<List<Car>> watchOwnedCars() =>
      watchTable(_local, FuelTable.cars, () async {
        final rows = await _local.read(
          FuelTable.cars,
          where: 'relation = ?',
          whereArgs: [CarRelation.owner.name],
          orderBy: 'brand COLLATE NOCASE, model COLLATE NOCASE',
        );
        return rows.map(CarModel.fromRow).toList();
      });

  @override
  Stream<List<Car>> watchDrivingCars() =>
      watchTable(_local, FuelTable.cars, () async {
        final rows = await _local.read(
          FuelTable.cars,
          where: 'relation = ?',
          whereArgs: [CarRelation.driver.name],
          orderBy: 'brand COLLATE NOCASE, model COLLATE NOCASE',
        );
        return rows.map(CarModel.fromRow).toList();
      });

  @override
  Stream<Car?> watchCar(String id) =>
      watchTable(_local, FuelTable.cars, () async {
        final rows = await _local.read(
          FuelTable.cars,
          where: 'id = ?',
          whereArgs: [id],
        );
        return rows.isEmpty ? null : CarModel.fromRow(rows.first);
      });

  @override
  Future<DateTime?> lastSyncedAt() => _local.lastSyncedAt(syncKey);

  // ── refresh ───────────────────────────────────────────────────────────

  @override
  Future<Either<FuelFailure, List<Car>>> refreshOwnedCars() => _guard(() async {
    final raw = await _remote.ownedCars();
    var cars = [for (final j in raw) CarModel.fromJson(j)];
    cars = await _withCategories(cars);
    await _local.replace(
      FuelTable.cars,
      [for (final c in cars) CarModel.toRow(c)],
      where: 'relation = ?',
      whereArgs: [CarRelation.owner.name],
    );
    await _local.markSynced(syncKey);
    return cars;
  });

  /// The category is on my ownership record of each car, not on the car
  /// (API.md §6). When the records can't be read, the cached category stays.
  Future<List<Car>> _withCategories(List<Car> cars) async {
    if (cars.isEmpty) return cars;
    Map<String, CarOwnershipRecord> records;
    try {
      records = await _myOwnerships();
    } on FuelFailure catch (f) {
      debugPrint('[CarsRepository] car-ownerships skipped: ${f.code.name}');
      return [
        for (final c in cars)
          switch (await _cached(c.id)) {
            final Car old => c.copyWith(
              ownershipCategory: old.ownershipCategory,
              ownershipRecordId: old.ownershipRecordId,
            ),
            null => c,
          },
      ];
    }
    return [
      for (final c in cars)
        switch (records[c.id]) {
          final CarOwnershipRecord r => c.copyWith(
            ownershipCategory: r.category,
            ownershipRecordId: r.id,
          ),
          null => c,
        },
    ];
  }

  /// `GET /car-ownerships/me`, one record per car (the newest wins).
  Future<Map<String, CarOwnershipRecord>> _myOwnerships() async =>
      CarOwnershipModel.newestPerCar(
        (await _remote.myOwnerships()).map(CarOwnershipModel.fromJson),
      );

  @override
  Future<Either<FuelFailure, List<Car>>> refreshDrivingCars() => _guard(
    () async {
      final raw = await _remote.drivingCars();
      final cars = [
        for (final j in raw) CarModel.fromJson(j, relation: CarRelation.driver),
      ];
      await _local.replace(
        FuelTable.cars,
        [for (final c in cars) CarModel.toRow(c)],
        where: 'relation = ?',
        whereArgs: [CarRelation.driver.name],
      );
      await _local.markSynced(drivingSyncKey);
      return cars;
    },
  );

  @override
  Future<Either<FuelFailure, Car>> refreshCar(String id) => _guard(() async {
    final json = await _remote.getCar(id);
    if (json == null) throw const FuelFailure(FuelErrorCode.notFound);
    final me = await _auth.getUserId();
    final cached = await _cached(id);
    var car = CarModel.fromJson(
      json,
      relation: me != null && readOwner(json) == me
          ? CarRelation.owner
          : CarRelation.driver,
    );
    if (car.ownershipCategory == null && cached != null) {
      car = car.copyWith(
        ownershipCategory: cached.ownershipCategory,
        ownershipRecordId: cached.ownershipRecordId,
      );
    }
    await _local.upsert(FuelTable.cars, [CarModel.toRow(car)]);
    return car;
  });

  @visibleForTesting
  static String readOwner(Map<String, dynamic> json) =>
      (json['ownerId'] ??
              (json['owner'] is Map ? (json['owner'] as Map)['id'] : null) ??
              '')
          .toString();

  // ── writes: the server first ──────────────────────────────────────────

  /// `POST /cars` makes my ownership record with category `private`; another
  /// category is then set on that record. The car exists either way: when
  /// the category can't be set, it stays `private` and a log line says why.
  @override
  Future<Either<FuelFailure, Car>> addCar(CarDraft draft) => _guard(() async {
    final raw = await _remote.createCar(_body(draft));
    if (raw == null) throw const FuelFailure(FuelErrorCode.unknown);
    var car = CarModel.fromJson(raw);
    OwnershipCategory? category = OwnershipCategory.private;
    String? recordId;
    try {
      final record = (await _myOwnerships())[car.id];
      recordId = record?.id;
      category = record?.category ?? category;
      if (record != null && draft.ownershipCategory != category) {
        await _remote.patchOwnership(
          record.id,
          FuelEnumCodec.ownershipToWire(draft.ownershipCategory),
        );
        category = draft.ownershipCategory;
      }
    } on FuelFailure catch (f) {
      debugPrint('[CarsRepository] category not set: ${f.code.name}');
    }
    car = car.copyWith(
      ownershipCategory: category,
      ownershipRecordId: recordId,
    );
    await _local.upsert(FuelTable.cars, [CarModel.toRow(car)]);
    return car;
  });

  @override
  Future<Either<FuelFailure, Car>> updateCar(String id, CarDraft draft) =>
      _guard(() async {
        final raw = await _remote.updateCar(id, _body(draft));
        if (raw == null) throw const FuelFailure(FuelErrorCode.notFound);
        final cached = await _cached(id);
        return _store(
          raw,
          fallbackCategory: cached?.ownershipCategory,
          recordId: cached?.ownershipRecordId,
        );
      });

  @override
  Future<Either<FuelFailure, Car>> changeCategory(
    Car car,
    OwnershipCategory category,
  ) => _guard(() async {
    // `PATCH /car-ownerships/:id` on my record of this car (API.md §6).
    final recordId =
        car.ownershipRecordId ?? (await _myOwnerships())[car.id]?.id;
    if (recordId == null) throw const FuelFailure(FuelErrorCode.notFound);
    await _remote.patchOwnership(
      recordId,
      FuelEnumCodec.ownershipToWire(category),
    );
    final updated = car.copyWith(
      ownershipCategory: category,
      ownershipRecordId: recordId,
    );
    await _local.upsert(FuelTable.cars, [CarModel.toRow(updated)]);
    return updated;
  });

  @override
  Future<Either<FuelFailure, Car>> unpairTag(String id) => _guard(() async {
    final raw = await _remote.unpairTag(id);
    if (raw == null) throw const FuelFailure(FuelErrorCode.notFound);
    final cached = await _cached(id);
    return _store(
      raw,
      fallbackCategory: cached?.ownershipCategory,
      recordId: cached?.ownershipRecordId,
    );
  });

  @override
  Future<Either<FuelFailure, Unit>> deleteCar(String id) => _guard(() async {
    await _remote.deleteCar(id);
    await _local.delete(FuelTable.cars, where: 'id = ?', whereArgs: [id]);
    return unit;
  });

  // ── helpers ───────────────────────────────────────────────────────────

  Future<Car?> _cached(String id) async {
    final rows = await _local.read(
      FuelTable.cars,
      where: 'id = ?',
      whereArgs: [id],
    );
    return rows.isEmpty ? null : CarModel.fromRow(rows.first);
  }

  Future<Car> _store(
    Map<String, dynamic> raw, {
    OwnershipCategory? fallbackCategory,
    String? recordId,
  }) async {
    var car = CarModel.fromJson(raw);
    if (car.ownershipCategory == null) {
      car = car.copyWith(
        ownershipCategory: fallbackCategory,
        ownershipRecordId: recordId,
      );
    }
    await _local.upsert(FuelTable.cars, [CarModel.toRow(car)]);
    return car;
  }

  /// The `POST /cars` / `PUT /cars/:id` fields, and nothing else: the owner
  /// is the caller and the server picks the image from brand and model; a
  /// field the DTO doesn't have is a 400 (API.md §1, §5). `nfcId` is sent
  /// only when the owner scanned a tag (FR-069, B-26).
  Map<String, Object?> _body(CarDraft d) {
    final plate = PlateRules.validate(d.plateInput);
    final tank = CarInputRules.parseLiters(d.tankCapacityInput);
    final km = CarInputRules.parseKm(d.lifetimeKmInput);
    if (!plate.isValid ||
        !tank.isValid ||
        !km.isValid ||
        d.vehicleCategory == null ||
        d.fuelType == null) {
      throw const FuelFailure(FuelErrorCode.invalidInput);
    }
    return {
      'brand': d.brand.trim(),
      'model': d.model.trim(),
      'licensePlate': plate.normalized,
      'vehicleCategory': FuelEnumCodec.vehicleCategoryToWire(
        d.vehicleCategory!,
      ),
      'fuelType': FuelEnumCodec.fuelTypeToWire(d.fuelType!),
      'lifeTimeKilometers': km.value,
      'tankCapacity': tank.value! / 1000,
      if (d.tagId != null) 'nfcId': d.tagId,
    };
  }

  Future<Either<FuelFailure, T>> _guard<T>(Future<T> Function() body) async {
    try {
      return right(await body());
    } on FuelFailure catch (f) {
      return left(f);
    }
  }
}
