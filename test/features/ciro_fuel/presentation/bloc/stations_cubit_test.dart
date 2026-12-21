import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/station.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/services/current_position_reader.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/stations_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fake_transactions_repository.dart';

class _Position implements CurrentPositionReader {
  _Position(this.result);

  PositionResult result;

  @override
  Future<PositionResult> currentPosition() async => result;
}

void main() {
  late FakeStationsRepository repo;

  setUp(() => repo = FakeStationsRepository());
  tearDown(() => repo.close());

  Future<void> pump() => Future<void>.delayed(Duration.zero);

  Station station(
    String id,
    String name,
    double lat,
    double lng, {
    bool active = true,
  }) => Station(
    id: id,
    name: name,
    address: '$name street',
    lat: lat,
    lng: lng,
    fuelTypes: const {FuelType.gasoline95},
    isActive: active,
  );

  // Roughly 0.9 km, 4.4 km and 11 km north of (24.70, 46.70).
  final near = station('near', 'Zed Station', 24.708, 46.70);
  final mid = station('mid', 'Alpha Station', 24.74, 46.70);
  final far = station('far', 'Mid Station', 24.80, 46.70);
  final inactive = station('off', 'Closed', 24.7001, 46.70, active: false);

  StationsCubit cubit(PositionResult position) =>
      StationsCubit(repo, _Position(position));

  test('lists active stations only', () async {
    final c = cubit(const PositionDenied());
    await c.open();
    repo.stations.add([near, inactive, mid]);
    await pump();
    expect([
      for (final e in c.state.entries) e.station.id,
    ], isNot(contains('off')));
    expect(c.state.entries, hasLength(2));
    await c.close();
  });

  test('location allowed: nearest first with distances', () async {
    final c = cubit(const PositionGranted(24.70, 46.70, 10));
    await c.open();
    repo.stations.add([far, mid, near]);
    await pump();
    expect(c.state.locationKnown, isTrue);
    expect(c.state.locationResolved, isTrue);
    expect(
      [for (final e in c.state.entries) e.station.id],
      ['near', 'mid', 'far'],
    );
    final d = [for (final e in c.state.entries) e.distanceM!];
    expect(d[0], inInclusiveRange(850, 920));
    expect(d[1], inInclusiveRange(4400, 4500));
    expect(d[0] < d[1] && d[1] < d[2], isTrue);
    await c.close();
  });

  test('location denied: by name, no distances', () async {
    final c = cubit(const PositionDenied());
    await c.open();
    repo.stations.add([near, far, mid]);
    await pump();
    expect(c.state.locationKnown, isFalse);
    expect(c.state.locationResolved, isTrue);
    expect(
      [for (final e in c.state.entries) e.station.name],
      ['Alpha Station', 'Mid Station', 'Zed Station'],
    );
    expect(c.state.entries.every((e) => e.distanceM == null), isTrue);
    await c.close();
  });

  test('every no-position outcome falls back to the name order', () async {
    for (final r in <PositionResult>[
      const PositionDeniedForever(),
      const PositionServiceOff(),
      const PositionTimeout(),
    ]) {
      final c = cubit(r);
      await c.open();
      repo.stations.add([near, mid]);
      await pump();
      expect(c.state.locationKnown, isFalse, reason: '$r');
      expect(c.state.entries.first.station.name, 'Alpha Station');
      await c.close();
    }
  });

  test('the stations appear even when the position is slow', () async {
    final c = cubit(const PositionGranted(24.70, 46.70, 10));
    final opened = c.open();
    repo.stations.add([near]);
    await pump();
    await opened;
    expect(c.state.loaded, isTrue);
    expect(c.state.entries, hasLength(1));
    await c.close();
  });

  test('offline keeps the cached list and shows "last updated"', () async {
    repo.stationsFailure = const FuelFailure(FuelErrorCode.offline);
    repo.synced['stations'] = DateTime.utc(2026, 5, 1);
    final c = cubit(const PositionDenied());
    await c.open();
    repo.stations.add([near]);
    await pump();
    expect(c.state.offline, isTrue);
    expect(c.state.entries, hasLength(1));
    expect(c.state.syncedAt, DateTime.utc(2026, 5, 1));
    await c.close();
  });

  test('distance is great-circle meters', () {
    expect(StationsCubit.distanceMeters(24.7, 46.7, 24.7, 46.7), 0);
    expect(
      StationsCubit.distanceMeters(24.7, 46.7, 24.8, 46.7),
      inInclusiveRange(11050, 11200),
    );
  });
}
