import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../../domain/entities/fuel_failure.dart';
import 'fuel_error_messages.dart';

/// What the caller was doing; it decides what a bare 404 or 403 means.
enum FuelOperation { start, step, complete, car, invitation, checkout, read }

/// Turns a Dio failure or a backend error envelope into a [FuelFailure]
/// (research R23). A B-09 `FUEL_*` code wins; until then the status plus the
/// exact message decides.
class FuelErrorMapper {
  FuelErrorMapper._();

  static const _codes = <String, FuelErrorCode>{
    'FUEL_CAR_NOT_FOUND': FuelErrorCode.tagNotLinked,
    'FUEL_NO_STATION_NEARBY': FuelErrorCode.notAtStation,
    'FUEL_STATION_INACTIVE': FuelErrorCode.stationInactive,
    'FUEL_NOT_CAR_DRIVER': FuelErrorCode.notDriverOfCar,
    'FUEL_CAR_INCOMPLETE': FuelErrorCode.carIncomplete,
    'FUEL_CAR_SESSION_ACTIVE': FuelErrorCode.carBusy,
    'FUEL_SESSION_EXPIRED': FuelErrorCode.sessionExpired,
    'FUEL_STEP_OUT_OF_ORDER': FuelErrorCode.stepOutOfOrder,
    'FUEL_SESSION_COMPLETE': FuelErrorCode.stepOutOfOrder,
    'FUEL_SESSION_CHANGED': FuelErrorCode.stepOutOfOrder,
    'FUEL_EVIDENCE_MISSING': FuelErrorCode.stepOutOfOrder,
    'FUEL_IMAGE_INVALID': FuelErrorCode.imageRejected,
    'FUEL_TANK_LEVEL_TOO_HIGH': FuelErrorCode.tankLevelTooHigh,
    'FUEL_PRICES_UNAVAILABLE': FuelErrorCode.pricesUnavailable,
    'FUEL_PAYMENTS_UNAVAILABLE': FuelErrorCode.checkoutUnavailable,
    'FUEL_PLATE_TAKEN': FuelErrorCode.plateTaken,
    'FUEL_DEVICE_TAKEN': FuelErrorCode.tagTaken,
    'FUEL_NOT_CAR_OWNER': FuelErrorCode.forbidden,
    'FUEL_INVITE_EXISTS': FuelErrorCode.inviteExists,
    'FUEL_NOT_FOUND': FuelErrorCode.notFound,
  };

  static FuelFailure fromDio(
    DioException e, {
    FuelOperation op = FuelOperation.read,
  }) {
    switch (e.type) {
      case DioExceptionType.connectionError:
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
        return const FuelFailure(FuelErrorCode.offline, message: 'offline');
      case DioExceptionType.unknown:
        if (e.error is SocketException) {
          return const FuelFailure(FuelErrorCode.offline, message: 'offline');
        }
        return FuelFailure(FuelErrorCode.unknown, message: '${e.message}');
      case DioExceptionType.badResponse:
        final r = e.response;
        return fromResponse(r?.statusCode, r?.data, op: op);
      case DioExceptionType.badCertificate:
      case DioExceptionType.cancel:
        return FuelFailure(FuelErrorCode.unknown, message: '${e.message}');
    }
  }

  static FuelFailure fromResponse(
    int? status,
    dynamic body, {
    FuelOperation op = FuelOperation.read,
  }) {
    String? error;
    String message = '';
    String? paymentId;
    if (body is Map) {
      final rawError = body['error'];
      if (rawError is String) error = rawError;
      final raw = body['message'];
      if (raw is String) {
        message = raw;
      } else if (raw is List) {
        message = raw.map((e) => e.toString()).join('\n');
      } else if (raw is Map) {
        message = raw['message']?.toString() ?? '';
        paymentId = raw['paymentId']?.toString();
      }
      paymentId ??= body['paymentId']?.toString();
    }

    FuelFailure make(FuelErrorCode code) => FuelFailure(
      code,
      message: message,
      statusCode: status,
      paymentId: paymentId,
    );

    if (error != null && error.startsWith('FUEL_')) {
      final byCode = _codes[error];
      if (byCode != null) {
        if (byCode == FuelErrorCode.tagNotLinked && op != FuelOperation.start) {
          return make(FuelErrorCode.notFound);
        }
        return make(byCode);
      }
      debugPrint('[FuelErrorMapper] unknown backend code: $error');
    }

    bool has(String s) => message.contains(s);

    switch (status) {
      case 400:
        if (has(FuelErrorMessages.checkoutEmailRequired)) {
          return make(FuelErrorCode.checkoutEmailRequired);
        }
        if (has(FuelErrorMessages.checkoutProfileIncomplete)) {
          return make(FuelErrorCode.checkoutProfileIncomplete);
        }
        if (has(FuelErrorMessages.tankLevelTooHigh)) {
          return make(FuelErrorCode.tankLevelTooHigh);
        }
        if (has(FuelErrorMessages.imageRequired) ||
            has(FuelErrorMessages.imageUnsupported) ||
            has(FuelErrorMessages.imageContentMismatch) ||
            has(FuelErrorMessages.fileTooLarge)) {
          return make(FuelErrorCode.imageRejected);
        }
        return make(FuelErrorCode.invalidInput);
      case 403:
        if (has(FuelErrorMessages.noLongerCarDriver)) {
          return make(FuelErrorCode.notDriverOfCar);
        }
        return make(
          op == FuelOperation.start
              ? FuelErrorCode.notDriverOfCar
              : FuelErrorCode.forbidden,
        );
      case 404:
        if (op == FuelOperation.start) {
          if (has(FuelErrorMessages.noStationNearby)) {
            return make(FuelErrorCode.notAtStation);
          }
          if (has(FuelErrorMessages.carNotFound)) {
            return make(FuelErrorCode.tagNotLinked);
          }
        }
        return make(FuelErrorCode.notFound);
      case 409:
        if (op == FuelOperation.invitation) {
          // Answered elsewhere, or the car was sold: a refresh shows which.
          if (has(FuelErrorMessages.inviteAnswered) ||
              has(FuelErrorMessages.inviteStale)) {
            return make(FuelErrorCode.inviteAnswered);
          }
          if (has(FuelErrorMessages.invitePending) ||
              has(FuelErrorMessages.driverAlreadyOnCar)) {
            return make(FuelErrorCode.inviteExists);
          }
        }
        if (has(FuelErrorMessages.plateTaken))
          return make(FuelErrorCode.plateTaken);
        if (has(FuelErrorMessages.tagTaken))
          return make(FuelErrorCode.tagTaken);
        if (has(FuelErrorMessages.noStationNearby))
          return make(FuelErrorCode.notAtStation);
        if (has(FuelErrorMessages.carFuelTypeMissing) ||
            has(FuelErrorMessages.carTankMissing)) {
          return make(FuelErrorCode.carIncomplete);
        }
        if (has(FuelErrorMessages.carBusy)) return make(FuelErrorCode.carBusy);
        // The session expired on the server: start again.
        if (has(FuelErrorMessages.carChangedOwner)) {
          return make(FuelErrorCode.sessionExpired);
        }
        if (has(FuelErrorMessages.stepOutOfOrder) ||
            has(FuelErrorMessages.alreadyComplete) ||
            has(FuelErrorMessages.evidenceMissing)) {
          return make(FuelErrorCode.stepOutOfOrder);
        }
        return make(FuelErrorCode.unknown);
      case 410:
        // An invitation expires (a batch filled up); so does a session.
        if (op == FuelOperation.invitation) {
          return make(FuelErrorCode.inviteAnswered);
        }
        return make(FuelErrorCode.sessionExpired);
      case 502:
        if (has(FuelErrorMessages.checkoutUncertain) && paymentId != null) {
          return make(FuelErrorCode.checkoutUncertain);
        }
        return make(FuelErrorCode.checkoutUnavailable);
      case 503:
        if (has(FuelErrorMessages.priceNotConfigured)) {
          return make(FuelErrorCode.pricesUnavailable);
        }
        return make(FuelErrorCode.checkoutUnavailable);
      default:
        return make(FuelErrorCode.unknown);
    }
  }
}
