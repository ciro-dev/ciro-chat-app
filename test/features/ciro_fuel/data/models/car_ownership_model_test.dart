import 'package:ciro_chat_app/features/ciro_fuel/data/datasources/cars_remote_data_source.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/models/car_ownership_model.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:flutter_test/flutter_test.dart';

import '../repositories/repo_test_harness.dart';

Map<String, dynamic> record(
  String id,
  String car,
  String category,
  String at,
) => {
  'id': id,
  'ownerId': 'o1',
  'carId': car,
  'category': category,
  'createdAt': at,
  'updatedAt': at,
};

void main() {
  test('a car ownership record', () {
    final r = CarOwnershipModel.fromJson(
      record('r1', 'c1', 'family', '2026-05-01T08:00:00.000Z'),
    );
    expect(r.id, 'r1');
    expect(r.carId, 'c1');
    expect(r.ownerId, 'o1');
    expect(r.category, OwnershipCategory.family);
  });

  test('an unknown category reads as null, not an error', () {
    final r = CarOwnershipModel.fromJson(
      record('r1', 'c1', 'fleet', '2026-05-01T08:00:00.000Z'),
    );
    expect(r.category, isNull);
  });

  test('several records for one car: the newest updatedAt wins', () {
    final records = [
      record('r1', 'c1', 'private', '2026-05-01T08:00:00.000Z'),
      record('r3', 'c1', 'business', '2026-05-03T08:00:00.000Z'),
      record('r2', 'c1', 'family', '2026-05-02T08:00:00.000Z'),
      record('r4', 'c2', 'family', '2026-05-01T08:00:00.000Z'),
    ].map(CarOwnershipModel.fromJson);
    final newest = CarOwnershipModel.newestPerCar(records);
    expect(newest['c1']!.id, 'r3');
    expect(newest['c1']!.category, OwnershipCategory.business);
    expect(newest['c2']!.id, 'r4');
  });

  group('over the wire', () {
    late RepoHarness h;
    late CarsRemoteDataSource remote;

    setUp(() async {
      h = await RepoHarness.create();
      remote = h.cars;
    });
    tearDown(() => h.dispose());

    test('GET /cars/me reads every page (API.md §1, §5)', () async {
      h.adapter.routes['GET /cars/me'] = (o) =>
          o.queryParameters['cursor'] == null
          ? page([carJson(id: 'c1', ownerId: 'o1')], 'p2')
          : page([carJson(id: 'c2', ownerId: 'o1')]);
      final list = await remote.ownedCars();
      expect(list.map((j) => j['id']), ['c1', 'c2']);
      expect(h.adapter.calls, ['GET /cars/me', 'GET /cars/me']);
    });

    test('pages ask for 100 rows, the most a page holds', () async {
      Map<String, dynamic>? query;
      h.adapter.routes['GET /cars/me/driving'] = (o) {
        query = o.queryParameters;
        return page(const []);
      };
      expect(await remote.drivingCars(), isEmpty);
      expect(query, {'limit': 100});
    });

    test('my car-ownerships, every page', () async {
      h.adapter.on(
        'GET /car-ownerships/me',
        page([record('r1', 'c1', 'family', '2026-05-01T08:00:00.000Z')]),
      );
      final list = await remote.myOwnerships();
      expect(
        CarOwnershipModel.fromJson(list.single).category,
        OwnershipCategory.family,
      );
    });

    test('PATCH /car-ownerships/:id sends the category alone', () async {
      Object? body;
      h.adapter.routes['PATCH /car-ownerships/r1'] = (o) {
        body = o.data;
        return Reply.ok(record('r1', 'c1', 'business', '2026-05-01T08:00:00Z'));
      };
      await remote.patchOwnership('r1', 'business');
      expect(body, {'category': 'business'});
    });
  });
}
