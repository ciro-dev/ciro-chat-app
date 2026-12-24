import 'package:ciro_chat_app/features/ciro_fuel/data/models/fuel_enum_codec.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/models/fuel_units.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('conversions to integer units', () {
    expect(FuelUnits.milliFromSar(2.33), 2330);
    expect(FuelUnits.halalasFromSar(104.2), 10420);
    expect(FuelUnits.mlFromLiters(44.72), 44720);
    expect(FuelUnits.mlFromLiters(60), 60000);
    expect(FuelUnits.milliFromSar(1.04), 1040);
  });

  test('send formats', () {
    expect(FuelUnits.litersToWire(44720), '44.72');
    expect(FuelUnits.litersToWire(45000), '45');
    expect(FuelUnits.litersToWire(44721), '44.721');
    expect(FuelUnits.halalasToWire(10420), '104.20');
    expect(FuelUnits.halalasToWire(5), '0.05');
    expect(FuelUnits.milliToWire(2330), '2.33');
    expect(FuelUnits.mlToWire3(45000), '45.000');
  });

  test('whole halalas', () {
    expect(FuelUnits.isWholeHalalas(2330), isTrue);
    expect(FuelUnits.isWholeHalalas(2335), isFalse);
  });

  group('enum codec', () {
    test('every wire value round-trips', () {
      for (final t in FuelType.values) {
        expect(FuelEnumCodec.fuelType(FuelEnumCodec.fuelTypeToWire(t)), t);
      }
      for (final t in VehicleCategory.values) {
        expect(
          FuelEnumCodec.vehicleCategory(FuelEnumCodec.vehicleCategoryToWire(t)),
          t,
        );
      }
      for (final t in OwnershipCategory.values) {
        expect(FuelEnumCodec.ownership(FuelEnumCodec.ownershipToWire(t)), t);
      }
      for (final t in SessionStatus.values) {
        expect(
          FuelEnumCodec.sessionStatus(FuelEnumCodec.sessionStatusToWire(t)),
          t,
        );
      }
      for (final t in RejectionReason.values) {
        expect(FuelEnumCodec.rejection(FuelEnumCodec.rejectionToWire(t)), t);
      }
      for (final t in PaymentStatus.values) {
        expect(
          FuelEnumCodec.paymentStatus(FuelEnumCodec.paymentStatusToWire(t)),
          t,
        );
      }
      for (final t in InvitationStatus.values) {
        expect(FuelEnumCodec.invitation(FuelEnumCodec.invitationToWire(t)), t);
      }
    });

    test('wire spellings match the backend', () {
      expect(FuelEnumCodec.fuelTypeToWire(FuelType.gasoline91), 'gasoline_91');
      expect(
        FuelEnumCodec.vehicleCategoryToWire(VehicleCategory.pickupTruck),
        'pickup_truck',
      );
      expect(
        FuelEnumCodec.vehicleCategoryToWire(VehicleCategory.commercialVan),
        'commercial_van',
      );
      expect(
        FuelEnumCodec.sessionStatusToWire(SessionStatus.tagScanned),
        'nfc-scanned',
      );
      expect(
        FuelEnumCodec.rejectionToWire(RejectionReason.litersExceedTank),
        'fuel-volume-exceeds-tank-capacity',
      );
    });

    test('the API.md §2.2 values are known', () {
      expect(
        FuelEnumCodec.sessionStatus('manual-review-pending'),
        SessionStatus.manualReviewPending,
      );
      expect(
        FuelEnumCodec.rejection('fuel-volume-exceeds-tank-space'),
        RejectionReason.litersExceedTankSpace,
      );
      expect(
        FuelEnumCodec.rejection('manual-review-rejected'),
        RejectionReason.manualReviewRejected,
      );
      expect(FuelEnumCodec.invitation('expired'), InvitationStatus.expired);
    });

    test('an unknown value gives null without throwing', () {
      expect(FuelEnumCodec.fuelType('plutonium'), isNull);
      expect(FuelEnumCodec.sessionStatus('weird'), isNull);
      expect(FuelEnumCodec.paymentStatus(null), isNull);
    });

    test('failure reason: absent is null, unknown is unknown', () {
      expect(FuelEnumCodec.failureReason(null), isNull);
      expect(
        FuelEnumCodec.failureReason('INSUFFICIENT_BALANCE'),
        PaymentFailureReason.insufficientBalance,
      );
      for (final w in [
        'WALLET_FROZEN',
        'LEDGER_REJECTED',
        'INVALID_AMOUNT',
        'MAX_ATTEMPTS',
        'TRANSFER_UNAVAILABLE',
      ]) {
        expect(
          FuelEnumCodec.failureReason(w),
          PaymentFailureReason.transferError,
          reason: w,
        );
      }
      // What older builds wrote into the cache still reads back.
      expect(
        FuelEnumCodec.failureReason('insufficient_balance'),
        PaymentFailureReason.insufficientBalance,
      );
      expect(
        FuelEnumCodec.failureReason('transfer_error'),
        PaymentFailureReason.transferError,
      );
      expect(FuelEnumCodec.failureReason('???'), PaymentFailureReason.unknown);
    });
  });

  test('payment weights are forward-only', () {
    expect(PaymentStatus.pending.weight, 0);
    expect(PaymentStatus.processing.weight, 1);
    expect(PaymentStatus.completed.weight, 2);
    expect(PaymentStatus.failed.isTerminal, isTrue);
  });
}
