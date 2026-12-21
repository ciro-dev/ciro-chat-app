import 'package:ciro_chat_app/features/ciro_fuel/data/models/fuel_transaction_model.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:flutter_test/flutter_test.dart';

import '../repositories/repo_test_harness.dart' show txJson;

void main() {
  group('list DTO', () {
    for (final entry in {
      'pending': PaymentStatus.pending,
      'processing': PaymentStatus.processing,
      'completed': PaymentStatus.completed,
      'failed': PaymentStatus.failed,
      'canceled': PaymentStatus.canceled,
    }.entries) {
      test('${entry.key} parses', () {
        final t = FuelTransactionModel.fromJson(txJson(status: entry.key))!;
        expect(t.status, entry.value);
        expect(t.id, 't1');
        expect(t.ownerId, 'o1');
        expect(t.carId, 'c1');
        expect(t.driverId, 'd1');
        expect(t.stationId, 'st1');
        expect(t.verificationId, 'v-t1');
        expect(t.fuelType, FuelType.gasoline95);
      });
    }

    test('amountPaid is halalas and amountRefueled is ml', () {
      final t = FuelTransactionModel.fromJson(txJson())!;
      expect(t.amountHalalas, 10420);
      expect(t.litersMl, 44720);
    });

    test('floating point values round to whole units', () {
      final t = FuelTransactionModel.fromJson(
        txJson(amountPaid: 19.99, amountRefueled: 8.575),
      )!;
      expect(t.amountHalalas, 1999);
      expect(t.litersMl, 8575);
    });

    test('failureReason present', () {
      final t = FuelTransactionModel.fromJson(
        txJson(
          status: 'failed',
          extra: {'failureReason': 'insufficient_balance'},
        ),
      )!;
      expect(t.failureReason, PaymentFailureReason.insufficientBalance);
      final e = FuelTransactionModel.fromJson(
        txJson(status: 'failed', extra: {'failureReason': 'transfer_error'}),
      )!;
      expect(e.failureReason, PaymentFailureReason.transferError);
    });

    test('failureReason absent: failed reads as unknown, others as null', () {
      expect(
        FuelTransactionModel.fromJson(txJson(status: 'failed'))!.failureReason,
        PaymentFailureReason.unknown,
      );
      expect(FuelTransactionModel.fromJson(txJson())!.failureReason, isNull);
    });

    test('an unknown status gives null', () {
      expect(FuelTransactionModel.fromJson(txJson(status: 'refunded')), isNull);
    });

    test('an unknown fuel type or no id gives null', () {
      expect(FuelTransactionModel.fromJson(txJson(fuelType: 'lpg')), isNull);
      expect(FuelTransactionModel.fromJson({...txJson(), 'id': null}), isNull);
    });

    test('a list DTO has no detail', () {
      expect(FuelTransactionModel.fromJson(txJson())!.detail, isNull);
    });
  });

  group('B-16 detail', () {
    Map<String, dynamic> detail([Map<String, dynamic> extra = const {}]) =>
        txJson(
          extra: {
            'car': {
              'id': 'c1',
              'brand': 'Toyota',
              'model': 'Camry',
              'licensePlate': 'ABC1234',
              'vehicleCategory': 'sedan',
              'fuelType': 'gasoline_95',
              'tankCapacity': 60,
              'lifeTimeKilometers': 12000,
            },
            'driver': {'id': 'd1', 'name': 'Sara', 'avatarUrl': '/a.png'},
            'station': {
              'id': 'st1',
              'name': 'Ciro Station',
              'address': 'Olaya',
            },
            'unitPrice': 2.33,
            'readings': {
              'before': {'odometerKm': 12000, 'distanceToEmptyKm': 40},
              'after': {'odometerKm': 12000, 'distanceToEmptyKm': 520},
            },
            'evidence': {
              'dashboardBefore': true,
              'pump': true,
              'dashboardAfter': false,
            },
            ...extra,
          },
        );

    test('car, driver, station, price, readings and evidence', () {
      final d = FuelTransactionModel.fromDetailJson(detail())!.detail!;
      expect(d.car!.brand, 'Toyota');
      expect(d.car!.licensePlate, 'ABC1234');
      expect(d.driver!.name, 'Sara');
      expect(d.driver!.avatarUrl, '/a.png');
      expect(d.station!.name, 'Ciro Station');
      expect(d.station!.address, 'Olaya');
      expect(d.unitPriceMilli, 2330);
      expect(d.readings.before!.odometerKm, 12000);
      expect(d.readings.before!.dteKm, 40);
      expect(d.readings.after!.dteKm, 520);
      expect(d.evidence, {CaptureStep.dashboardBefore, CaptureStep.pump});
      expect(d.evidenceVisible, isTrue);
    });

    test('no photo at all is not visible evidence', () {
      final d = FuelTransactionModel.fromDetailJson(
        detail({
          'evidence': {
            'dashboardBefore': false,
            'pump': false,
            'dashboardAfter': false,
          },
        }),
      )!.detail!;
      expect(d.evidenceVisible, isFalse);
    });

    test('skipped and owner-entered flags come through', () {
      final d = FuelTransactionModel.fromDetailJson(
        detail({
          'skipped': {'beforeAt': '2026-05-10T07:58:00.000Z'},
          'pumpEnteredByOwnerAt': '2026-05-10T08:01:00.000Z',
        }),
      )!.detail!;
      expect(d.readings.beforeSkipped, isTrue);
      expect(d.readings.afterSkipped, isFalse);
      expect(d.readings.pumpEnteredByOwner, isTrue);
    });

    test('ocrRaw is never read, even when the server sends it', () {
      final d = FuelTransactionModel.fromDetailJson(
        detail({
          'readings': {
            'before': {'odometerKm': 1, 'ocrRaw': 'SECRET'},
          },
        }),
      )!.detail!;
      expect(d.readings.before!.ocrRaw, '');
    });

    test('a detail from before B-16 (ids only) has no detail', () {
      final t = FuelTransactionModel.fromDetailJson(txJson())!;
      expect(t.detail, isNull);
      expect(t.amountHalalas, 10420);
    });

    test('a detail with ids only in car/driver/station has no detail', () {
      final t = FuelTransactionModel.fromDetailJson(
        txJson(
          extra: {
            'car': {'id': 'c1'},
            'driver': {'id': 'd1'},
            'station': {'id': 'st1'},
          },
        ),
      )!;
      expect(t.detail, isNull);
    });
  });

  group('cache row', () {
    test('round-trips the list fields', () {
      final t = FuelTransactionModel.fromJson(
        txJson(status: 'failed', extra: {'failureReason': 'transfer_error'}),
      )!;
      final back = FuelTransactionModel.fromRow(FuelTransactionModel.toRow(t))!;
      expect(back, t);
    });

    test('round-trips the detail through detail_json', () {
      final json = txJson(
        extra: {
          'driver': {'id': 'd1', 'name': 'Sara'},
          'unitPrice': 2.33,
          'evidence': {
            'dashboardBefore': true,
            'pump': true,
            'dashboardAfter': true,
          },
        },
      );
      final t = FuelTransactionModel.fromDetailJson(json)!;
      final row = FuelTransactionModel.toRow(t, detailJson: json);
      expect(row['detail_json'], isA<String>());
      final back = FuelTransactionModel.fromRow(row)!;
      expect(back.detail, t.detail);
      expect(back.detail!.evidence.length, 3);
    });

    test('a damaged detail_json still gives the transaction', () {
      final t = FuelTransactionModel.fromJson(txJson())!;
      final row = {...FuelTransactionModel.toRow(t), 'detail_json': '{nope'};
      final back = FuelTransactionModel.fromRow(row)!;
      expect(back.id, 't1');
      expect(back.detail, isNull);
    });
  });
}
