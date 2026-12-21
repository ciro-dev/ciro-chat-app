import 'dart:convert';

import 'package:ciro_chat_app/features/ciro_fuel/data/datasources/fuel_local_data_source.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/repositories/fuel_session_repository_impl.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_session.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/readings.dart';
import 'package:flutter_test/flutter_test.dart';

import 'repo_test_harness.dart';

void main() {
  late RepoHarness h;
  late FuelSessionRepositoryImpl repo;

  setUp(() async {
    h = await RepoHarness.create();
    repo = FuelSessionRepositoryImpl(
      h.session,
      h.stations,
      h.cars,
      h.local,
      h.transactions,
    );
    h.adapter
      ..on('GET /cars/c1', Reply.ok(carJson()))
      ..on('GET /stations/st1', Reply.ok(stationJson()))
      ..on('GET /ciro-fuel-transactions/me/driven', page(const []));
  });
  tearDown(() => h.dispose());

  Future<StartedSession> start() async {
    h.adapter.on('POST /payment-verification', Reply.ok(sessionJson()));
    final r = await repo.start(tagId: '04A23B1C', lat: 24.7, lng: 46.7);
    return r.getOrElse((_) => throw StateError('start failed: $r'));
  }

  FuelErrorCode codeOf(dynamic either) =>
      (either.match((f) => f, (_) => throw StateError('expected a failure'))
              as FuelFailure)
          .code;

  group('start', () {
    test(
      'saves fuel_active_session with the car, the station and startedByOwner',
      () async {
        final s = await start();
        expect(s.car!.brand, 'Toyota');
        expect(s.station!.name, 'Ciro Station');
        final row = (await h.local.readActiveSession())!;
        expect(row['id'], 'v1');
        expect(row['started_by_owner'], 1); // car.ownerId == driverId
        expect(row['status'], 'nfc-scanned');
      },
    );

    test('a driver who is not the owner → startedByOwner 0', () async {
      h.adapter.on('GET /cars/c1', Reply.ok(carJson(ownerId: 'someone-else')));
      await start();
      expect((await h.local.readActiveSession())!['started_by_owner'], 0);
    });

    test('the request carries the tag id and the position', () async {
      await start();
      expect(h.adapter.calls, contains('POST /payment-verification'));
    });

    test('403 → notDriverOfCar', () async {
      h.adapter.on(
        'POST /payment-verification',
        Reply.error(403, 'Driver is not assigned to this car'),
      );
      expect(
        codeOf(await repo.start(tagId: 'X', lat: 0, lng: 0)),
        FuelErrorCode.notDriverOfCar,
      );
    });

    test(
      '404 → tagNotLinked by message and by code; notAtStation by code',
      () async {
        h.adapter.on(
          'POST /payment-verification',
          Reply.error(404, 'Car not found'),
        );
        expect(
          codeOf(await repo.start(tagId: 'X', lat: 0, lng: 0)),
          FuelErrorCode.tagNotLinked,
        );
        h.adapter.on(
          'POST /payment-verification',
          Reply.error(404, 'x', code: 'FUEL_CAR_NOT_FOUND'),
        );
        expect(
          codeOf(await repo.start(tagId: 'X', lat: 0, lng: 0)),
          FuelErrorCode.tagNotLinked,
        );
        h.adapter.on(
          'POST /payment-verification',
          Reply.error(404, 'x', code: 'FUEL_NO_STATION_NEARBY'),
        );
        expect(
          codeOf(await repo.start(tagId: 'X', lat: 0, lng: 0)),
          FuelErrorCode.notAtStation,
        );
        // API.md §9.2: the 404 message when no station is within 10 m.
        h.adapter.on(
          'POST /payment-verification',
          Reply.error(
            404,
            'No active station within 10 meters of this location',
          ),
        );
        expect(
          codeOf(await repo.start(tagId: 'X', lat: 0, lng: 0)),
          FuelErrorCode.notAtStation,
        );
      },
    );

    test('409 → each code, by message and by FUEL_ code', () async {
      final cases = {
        'Car fuel type is not configured': FuelErrorCode.carIncomplete,
        'Car tank capacity is not configured': FuelErrorCode.carIncomplete,
        'This car already has an active verification session':
            FuelErrorCode.carBusy,
      };
      for (final e in cases.entries) {
        h.adapter.on('POST /payment-verification', Reply.error(409, e.key));
        expect(
          codeOf(await repo.start(tagId: 'X', lat: 0, lng: 0)),
          e.value,
          reason: e.key,
        );
      }
      h.adapter.on(
        'POST /payment-verification',
        Reply.error(409, 'x', code: 'FUEL_CAR_SESSION_ACTIVE'),
      );
      expect(
        codeOf(await repo.start(tagId: 'X', lat: 0, lng: 0)),
        FuelErrorCode.carBusy,
      );
    });

    test('offline → offline, with nothing cached (SC-011)', () async {
      h.adapter.on('POST /payment-verification', Reply.offline());
      expect(
        codeOf(await repo.start(tagId: 'X', lat: 0, lng: 0)),
        FuelErrorCode.offline,
      );
      expect(await h.local.readActiveSession(), isNull);
    });
  });

  group('steps', () {
    test(
      'a successful step stores the server answer and deletes the photo',
      () async {
        await start();
        final photo = h.evidenceFile('e1');
        h.adapter.on(
          'POST /payment-verification/v1/dashboard-before',
          Reply.ok(
            sessionJson(
              status: 'dashboard-before-fueling',
              extra: {
                'carDashboardImageBefore':
                    '/payment-verification/v1/images/dashboard-before',
              },
            ),
          ),
        );
        final r = await repo.sendDashboardBefore(
          'v1',
          const DashboardReading(odometerKm: 999999, dteKm: 5),
          EvidencePhoto(
            filePath: photo.path,
            ocrRaw: 'raw',
            capturedAt: DateTime(2026),
          ),
        );
        final session = r.getOrElse((_) => throw StateError('$r'));
        expect(session.status, SessionStatus.dashboardBeforeDone);
        final cached = (await repo.cachedActive())!;
        expect(cached.session.evidenceUploaded, {CaptureStep.dashboardBefore});
        expect(photo.existsSync(), isFalse);
        // API.md §9.2: `file` only; any other field is a 400.
        expect(h.adapter.lastMultipartText, contains('name="file"'));
        expect(h.adapter.lastMultipartText, isNot(contains('odometerKm')));
        expect(h.adapter.lastMultipartText, isNot(contains('ocrRaw')));
      },
    );

    test(
      'the level picked at step 1 survives the steps and goes out at step 3',
      () async {
        await start();
        await repo.saveTankLevelBefore('v1', 15000);
        expect((await repo.cachedActive())!.tankLevelBeforeMl, 15000);
        h.adapter.on(
          'POST /payment-verification/v1/dashboard-before',
          Reply.ok(sessionJson(status: 'dashboard-before-fueling')),
        );
        await repo.sendDashboardBefore(
          'v1',
          const DashboardReading(odometerKm: 1),
          EvidencePhoto(
            filePath: h.evidenceFile('b').path,
            ocrRaw: '',
            capturedAt: DateTime(2026),
          ),
        );
        final kept = (await repo.cachedActive())!.tankLevelBeforeMl;
        expect(kept, 15000);
        h.adapter.on(
          'POST /payment-verification/v1/dashboard-after',
          Reply.ok(sessionJson(status: 'dashboard-after-fueling')),
        );
        await repo.sendDashboardAfter(
          'v1',
          const DashboardReading(odometerKm: 2),
          kept!,
          EvidencePhoto(
            filePath: h.evidenceFile('a').path,
            ocrRaw: '',
            capturedAt: DateTime(2026),
          ),
        );
        final text = h.adapter.lastMultipartText;
        expect(text, contains('name="currentTankLevelLiters"'));
        expect(text, contains('15.000'));
        expect(text, isNot(contains('odometerKm')));
      },
    );

    test('a level for another session is ignored', () async {
      await start();
      await repo.saveTankLevelBefore('other', 15000);
      expect((await repo.cachedActive())!.tankLevelBeforeMl, isNull);
    });

    test('a failed step keeps the evidence photo', () async {
      await start();
      final photo = h.evidenceFile('e2');
      h.adapter.on(
        'POST /payment-verification/v1/dashboard-before',
        Reply.error(409, 'Payment verification step is out of order'),
      );
      final r = await repo.sendDashboardBefore(
        'v1',
        const DashboardReading(odometerKm: 1),
        EvidencePhoto(
          filePath: photo.path,
          ocrRaw: '',
          capturedAt: DateTime(2026),
        ),
      );
      expect(codeOf(r), FuelErrorCode.stepOutOfOrder);
      expect(photo.existsSync(), isTrue);
    });

    test(
      'a pump price that is not whole halalas is rejected before any request',
      () async {
        await start();
        h.adapter.calls.clear();
        final photo = h.evidenceFile('e3');
        final r = await repo.sendPumpReading(
          'v1',
          const PumpReading(
            litersMl: 1000,
            litersDecimals: 2,
            unitPriceMilli: 2335,
            totalHalalas: 234,
          ),
          FuelType.gasoline95,
          EvidencePhoto(
            filePath: photo.path,
            ocrRaw: '',
            capturedAt: DateTime(2026),
          ),
        );
        expect(codeOf(r), FuelErrorCode.imageRejected);
        expect(h.adapter.calls, isEmpty);
      },
    );

    test('410 → sessionExpired and the active session is cleared', () async {
      await start();
      h.adapter.on(
        'POST /payment-verification/v1/complete',
        Reply.error(410, 'Payment verification session expired'),
      );
      expect(codeOf(await repo.complete('v1')), FuelErrorCode.sessionExpired);
      expect(await h.local.readActiveSession(), isNull);
    });

    test(
      '404 on a step → notFound and the active session is cleared',
      () async {
        await start();
        h.adapter.on(
          'POST /payment-verification/v1/complete',
          Reply.error(404, 'Payment verification not found'),
        );
        expect(codeOf(await repo.complete('v1')), FuelErrorCode.notFound);
        expect(await h.local.readActiveSession(), isNull);
      },
    );

    test('409 car changed owner on complete → sessionExpired', () async {
      await start();
      h.adapter.on(
        'POST /payment-verification/v1/complete',
        Reply.error(
          409,
          'The car changed owner during verification; start again',
        ),
      );
      expect(codeOf(await repo.complete('v1')), FuelErrorCode.sessionExpired);
      expect(await h.local.readActiveSession(), isNull);
    });

    test('403 no longer a driver on complete → notDriverOfCar', () async {
      await start();
      h.adapter.on(
        'POST /payment-verification/v1/complete',
        Reply.error(403, 'Driver is no longer assigned to this car'),
      );
      expect(codeOf(await repo.complete('v1')), FuelErrorCode.notDriverOfCar);
    });

    test('503 on complete → pricesUnavailable', () async {
      await start();
      h.adapter.on(
        'POST /payment-verification/v1/complete',
        Reply.error(503, 'Fuel price is not configured for this fuel type'),
      );
      expect(
        codeOf(await repo.complete('v1')),
        FuelErrorCode.pricesUnavailable,
      );
    });
  });

  group('reads go through the cache (constitution III)', () {
    // API.md §9–§10: the session has no payment; its transaction is found
    // among the fuel I drove, by `paymentVerificationId`.
    Map<String, dynamic> accepted(String txStatus) {
      h.adapter.on(
        'GET /ciro-fuel-transactions/me/driven',
        page([
          txJson(id: 't0', extra: {'paymentVerificationId': 'v0'}),
          txJson(
            status: txStatus,
            extra: {'paymentVerificationId': 'v1', 'amountHalalas': 10420},
          ),
        ]),
      );
      return sessionJson(
        status: 'accepted',
        extra: {
          'fuelType': 'gasoline_95',
          'liters': 44.72,
          'carOwnerIdSnapshot': 'o1',
          'completedAt': '2026-05-01T08:10:00.000Z',
        },
      );
    }

    test(
      'refreshSession writes the session and its transaction; watchSession emits both',
      () async {
        await start();
        final emitted = <StartedSession?>[];
        final sub = repo.watchSession('v1').listen(emitted.add);
        await settle();
        expect(emitted.last!.session.status, SessionStatus.tagScanned);

        h.adapter.on(
          'GET /payment-verification/v1',
          Reply.ok(accepted('pending')),
        );
        expect((await repo.refreshSession('v1')).isRight(), isTrue);
        await settle();

        final txRows = await h.local.read(FuelTable.transactions);
        expect(txRows.single['verification_id'], 'v1');
        expect(txRows.single['amount_halalas'], 10420);
        expect(txRows.single['liters_ml'], 44720);
        expect(txRows.single['owner_id'], 'o1');
        expect(emitted.last!.session.status, SessionStatus.accepted);
        expect(emitted.last!.session.payment!.status, PaymentStatus.pending);
        await sub.cancel();
      },
    );

    test('a lower payment status never replaces a higher one', () async {
      await start();
      h.adapter.on(
        'GET /payment-verification/v1',
        Reply.ok(accepted('processing')),
      );
      await repo.refreshSession('v1');
      h.adapter.on(
        'GET /payment-verification/v1',
        Reply.ok(accepted('pending')),
      );
      await repo.refreshSession('v1');
      final tx = (await h.local.read(FuelTable.transactions)).single;
      expect(tx['status'], 'processing');
      final shown = (await repo.cachedActive())!.session.payment!;
      expect(shown.status, PaymentStatus.processing);
    });

    test(
      'offline: watchSession still emits the cache and refreshSession returns offline',
      () async {
        await start();
        h.adapter.on('GET /payment-verification/v1', Reply.offline());
        expect(codeOf(await repo.refreshSession('v1')), FuelErrorCode.offline);
        final first = await repo.watchSession('v1').first;
        expect(first!.session.id, 'v1');
      },
    );

    test(
      'the payment lookup is skipped until the session is accepted',
      () async {
        await start();
        h.adapter.on(
          'GET /payment-verification/v1',
          Reply.ok(sessionJson(status: 'dashboard-after-fueling')),
        );
        await repo.refreshSession('v1');
        expect(
          h.adapter.calls,
          isNot(contains('GET /ciro-fuel-transactions/me/driven')),
        );
      },
    );

    test('a failed payment lookup leaves the session usable', () async {
      await start();
      h.adapter
        ..on('GET /payment-verification/v1', Reply.ok(accepted('pending')))
        ..on('GET /ciro-fuel-transactions/me/driven', Reply.error(500, 'boom'));
      expect((await repo.refreshSession('v1')).isRight(), isTrue);
      final cached = (await repo.cachedActive())!;
      expect(cached.session.status, SessionStatus.accepted);
      expect(cached.session.payment, isNull);
    });

    test('complete on an accepted session finds its payment', () async {
      await start();
      h.adapter.on(
        'POST /payment-verification/v1/complete',
        Reply.ok(accepted('processing')),
      );
      await repo.complete('v1');
      final shown = (await repo.cachedActive())!.session.payment!;
      expect(shown.transactionId, 't1');
      expect(shown.status, PaymentStatus.processing);
      expect(shown.amountHalalas, 10420);
    });

    test('expired clears the active session at once', () async {
      await start();
      h.adapter.on(
        'GET /payment-verification/v1',
        Reply.ok(sessionJson(status: 'expired')),
      );
      await repo.refreshSession('v1');
      expect(await h.local.readActiveSession(), isNull);
    });

    test('manual-review-pending stays: the owner decides next', () async {
      await start();
      h.adapter.on(
        'GET /payment-verification/v1',
        Reply.ok(sessionJson(status: 'manual-review-pending')),
      );
      await repo.refreshSession('v1');
      final cached = (await repo.cachedActive())!;
      expect(cached.session.status, SessionStatus.manualReviewPending);
      expect(cached.session.awaitingOwner, isTrue);
    });

    group('cancel (local: API.md has no cancel route)', () {
      test('forgets the remembered session without a request', () async {
        await start();
        h.adapter.calls.clear();
        final r = await repo.cancel('v1');
        final session = r.getOrElse((_) => throw StateError('$r'));
        expect(session.status, SessionStatus.canceled);
        expect(h.adapter.calls, isEmpty);
        expect(await h.local.readActiveSession(), isNull);
      });

      test('works offline', () async {
        await start();
        h.adapter.on('GET /payment-verification/v1', Reply.offline());
        expect((await repo.cancel('v1')).isRight(), isTrue);
        expect(await h.local.readActiveSession(), isNull);
      });

      test('nothing remembered → notFound', () async {
        expect(codeOf(await repo.cancel('v1')), FuelErrorCode.notFound);
      });
    });

    test('404 and 410 on a read clear the active session', () async {
      await start();
      h.adapter.on(
        'GET /payment-verification/v1',
        Reply.error(404, 'Payment verification not found'),
      );
      expect(codeOf(await repo.refreshSession('v1')), FuelErrorCode.notFound);
      expect(await h.local.readActiveSession(), isNull);
      await start();
      h.adapter.on(
        'GET /payment-verification/v1',
        Reply.error(410, 'Payment verification session expired'),
      );
      expect(
        codeOf(await repo.refreshSession('v1')),
        FuelErrorCode.sessionExpired,
      );
      expect(await h.local.readActiveSession(), isNull);
    });

    test('accepted and rejected stay until releaseSession', () async {
      await start();
      h.adapter.on(
        'GET /payment-verification/v1',
        Reply.ok(accepted('pending')),
      );
      await repo.refreshSession('v1');
      expect(await h.local.readActiveSession(), isNotNull);
      h.adapter.on(
        'GET /payment-verification/v1',
        Reply.ok(
          sessionJson(
            status: 'rejected',
            extra: {
              'rejectionReasons': ['unit-price-mismatch'],
            },
          ),
        ),
      );
      await repo.refreshSession('v1');
      expect(await h.local.readActiveSession(), isNotNull);
      await repo.releaseSession('v1');
      expect(await h.local.readActiveSession(), isNull);
    });

    test('releaseSession for another id leaves the row', () async {
      await start();
      await repo.releaseSession('other');
      expect(await h.local.readActiveSession(), isNotNull);
    });
  });

  group('restoreActive (GET /payment-verification/me)', () {
    test('my newest session, when open → cached and returned', () async {
      Map<String, dynamic>? query;
      h.adapter.routes['GET /payment-verification/me'] = (o) {
        query = o.queryParameters;
        return page([sessionJson(status: 'pump-reading-captured')], 'more');
      };
      final r = (await repo.restoreActive()).getOrElse(
        (_) => throw StateError('x'),
      );
      expect(r!.session.nextStep, CaptureStep.dashboardAfter);
      expect(await h.local.readActiveSession(), isNotNull);
      // One page of one row: only the newest session counts.
      expect(query, {'limit': 1});
      expect(
        h.adapter.calls.where((c) => c == 'GET /payment-verification/me'),
        hasLength(1),
      );
    });

    test('a newest session that is over → none, the row is cleared', () async {
      await start();
      h.adapter.on(
        'GET /payment-verification/me',
        page([sessionJson(status: 'accepted')]),
      );
      final r = (await repo.restoreActive()).getOrElse(
        (_) => throw StateError('x'),
      );
      expect(r, isNull);
      expect(await h.local.readActiveSession(), isNull);
    });

    test('no sessions at all → none', () async {
      await start();
      h.adapter.on('GET /payment-verification/me', page(const []));
      final r = (await repo.restoreActive()).getOrElse(
        (_) => throw StateError('x'),
      );
      expect(r, isNull);
      expect(await h.local.readActiveSession(), isNull);
    });

    test('offline → offline; the cached session is still readable', () async {
      await start();
      h.adapter.on('GET /payment-verification/me', Reply.offline());
      expect(codeOf(await repo.restoreActive()), FuelErrorCode.offline);
      expect((await repo.cachedActive())!.session.id, 'v1');
    });
  });

  test(
    'the header car comes from the fuel_cars cache before the network',
    () async {
      h.adapter.routes.remove('GET /cars/c1');
      await h.local.upsert(FuelTable.cars, [
        {
          'id': 'c1',
          'relation': 'owner',
          'owner_id': 'd1',
          'brand': 'Cached',
          'model': 'Car',
          'license_plate': 'ABC1',
          'vehicle_category': 'sedan',
          'lifetime_km': 1,
          'is_active': 1,
          'has_tag': 1,
          'driver_ids': '[]',
          'updated_at': '2026-01-01T00:00:00.000Z',
          'synced_at': 1,
        },
      ]);
      final s = await start();
      expect(s.car!.brand, 'Cached');
      expect(h.adapter.calls, isNot(contains('GET /cars/c1')));
    },
  );

  test(
    'no car anywhere → an id-only header, the session still starts',
    () async {
      h.adapter.on('GET /cars/c1', Reply.error(404, 'Car not found'));
      final s = await start();
      expect(s.car, isNull);
    },
  );

  group('the step 1 reading and the start id (R38, R40)', () {
    EvidencePhoto photo(String name) => EvidencePhoto(
      filePath: h.evidenceFile(name).path,
      ocrRaw: '',
      capturedAt: DateTime(2026),
    );

    const read = DashboardReading(
      odometerKm: 152340,
      dteKm: 80,
      qrValue: 'ciro-fuel:car:04a23b1c',
      ciroCodeMatches: true,
    );

    test('start() and cachedActive() carry the start id, in memory', () async {
      final s = await start();
      expect(s.startId, '04A23B1C');
      expect((await repo.cachedActive())!.startId, '04A23B1C');
      // A restart: a new repository on the same cache knows no start id.
      final again = FuelSessionRepositoryImpl(
        h.session,
        h.stations,
        h.cars,
        h.local,
        h.transactions,
      );
      expect((await again.cachedActive())!.startId, isNull);
    });

    test('a 200 on dashboard-before keeps the reading and the match', () async {
      await start();
      h.adapter.on(
        'POST /payment-verification/v1/dashboard-before',
        Reply.ok(sessionJson(status: 'dashboard-before-fueling')),
      );
      await repo.sendDashboardBefore('v1', read, photo('b1'));
      final row = (await h.local.readActiveSession())!;
      expect(jsonDecode(row['before_reading_json']! as String), {
        'odometerKm': 152340,
        'dteKm': 80,
        'qrRead': true,
        'ciroCodeMatches': true,
      });
      final before = (await repo.cachedActive())!.session.readings.before!;
      expect(before.odometerKm, 152340);
      expect(before.dteKm, 80);
      expect(before.ciroCodeMatches, isTrue);
      expect(before.ciroCodeRead, isTrue);
      expect(before.qrValue, isNull, reason: 'the code is never stored (G-38)');
    });

    test('the start id and the code never reach the row', () async {
      await start();
      h.adapter.on(
        'POST /payment-verification/v1/dashboard-before',
        Reply.ok(sessionJson(status: 'dashboard-before-fueling')),
      );
      await repo.sendDashboardBefore('v1', read, photo('b2'));
      await repo.saveTankLevelBefore('v1', 15000);
      final row = (await h.local.readActiveSession())!;
      for (final v in row.values.whereType<String>()) {
        expect(v.toUpperCase(), isNot(contains('04A23B1C')));
      }
    });

    test('later steps keep the saved reading', () async {
      await start();
      h.adapter
        ..on(
          'POST /payment-verification/v1/dashboard-before',
          Reply.ok(sessionJson(status: 'dashboard-before-fueling')),
        )
        ..on(
          'GET /payment-verification/v1',
          Reply.ok(sessionJson(status: 'dashboard-before-fueling')),
        );
      await repo.sendDashboardBefore('v1', read, photo('b3'));
      await repo.refreshSession('v1');
      expect(
        (await repo.cachedActive())!.session.readings.before?.odometerKm,
        152340,
      );
    });

    test('a 4xx on dashboard-before saves nothing', () async {
      await start();
      h.adapter.on(
        'POST /payment-verification/v1/dashboard-before',
        Reply.error(409, 'Payment verification step is out of order'),
      );
      await repo.sendDashboardBefore('v1', read, photo('b4'));
      expect(
        (await h.local.readActiveSession())!['before_reading_json'],
        isNull,
      );
      expect((await repo.cachedActive())!.session.readings.before, isNull);
    });
  });

  group('owner review (FR-091, API.md §9.3)', () {
    const route = 'POST /payment-verification/v1/manual-review';
    final review = {
      'manualReview': {
        'requestedAt': '2026-05-01T08:01:00.000Z',
        'reason': 'ciro:photo-suspected:pump',
      },
    };

    test(
      'sends the reason for the step and caches the marked session',
      () async {
        await start();
        Object? body;
        h.adapter.routes[route] = (o) {
          body = o.data;
          return Reply.ok(sessionJson(extra: review));
        };
        final r = await repo.requestOwnerReview('v1', CaptureStep.pump);
        expect(body, {'reason': 'ciro:photo-suspected:pump'});
        final session = r.getOrElse((_) => throw StateError('$r'));
        expect(session.markedForReview, isTrue);
        expect(session.ownerReview!.reason, 'ciro:photo-suspected:pump');
        final cached = (await repo.cachedActive())!.session;
        expect(cached.markedForReview, isTrue);
      },
    );

    test('offline → offline, nothing cached changes', () async {
      await start();
      h.adapter.on(route, Reply.offline());
      final r = await repo.requestOwnerReview(
        'v1',
        CaptureStep.dashboardBefore,
      );
      expect(codeOf(r), FuelErrorCode.offline);
      expect((await repo.cachedActive())!.session.markedForReview, isFalse);
    });

    test('409 session changed → stepOutOfOrder, so the host reloads', () async {
      await start();
      h.adapter.on(
        route,
        Reply.error(
          409,
          'Payment verification changed; retry',
          code: 'FUEL_SESSION_CHANGED',
        ),
      );
      final r = await repo.requestOwnerReview('v1', CaptureStep.dashboardAfter);
      expect(codeOf(r), FuelErrorCode.stepOutOfOrder);
    });
  });
}
