import 'dart:io';

import 'package:ciro_chat_app/features/ciro_fuel/data/datasources/fuel_error_mapper.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> body(
  String message, {
  String error = 'Conflict',
  Object? raw,
}) => {'success': false, 'error': error, 'message': raw ?? message};

FuelErrorCode map(
  int status,
  String message, {
  FuelOperation op = FuelOperation.read,
  String error = 'Conflict',
}) => FuelErrorMapper.fromResponse(
  status,
  body(message, error: error),
  op: op,
).code;

void main() {
  group('status plus exact message', () {
    test('start: 403 notDriverOfCar, elsewhere forbidden', () {
      expect(
        map(403, 'Driver is not assigned to this car', op: FuelOperation.start),
        FuelErrorCode.notDriverOfCar,
      );
      expect(
        map(403, 'Forbidden', op: FuelOperation.car),
        FuelErrorCode.forbidden,
      );
    });

    test(
      'complete: 403 after the owner removed the driver is notDriverOfCar',
      () {
        expect(
          map(
            403,
            'Driver is no longer assigned to this car',
            op: FuelOperation.complete,
          ),
          FuelErrorCode.notDriverOfCar,
        );
      },
    );

    test('start: 404 Car not found is tagNotLinked', () {
      expect(
        map(404, 'Car not found', op: FuelOperation.start),
        FuelErrorCode.tagNotLinked,
      );
    });

    test('start: 404 with no station nearby is notAtStation (B-10)', () {
      expect(
        map(
          404,
          'No station exists within 75 meters of this location',
          op: FuelOperation.start,
          error: 'FUEL_NO_STATION_NEARBY',
        ),
        FuelErrorCode.notAtStation,
      );
      expect(
        map(
          404,
          'No station exists within 75 meters of this location',
          op: FuelOperation.start,
        ),
        FuelErrorCode.notAtStation,
      );
    });

    test('404 elsewhere is notFound, including Car not found on complete', () {
      expect(
        map(404, 'Car not found', op: FuelOperation.complete),
        FuelErrorCode.notFound,
      );
      expect(
        map(404, 'Payment verification not found', op: FuelOperation.step),
        FuelErrorCode.notFound,
      );
      expect(map(404, 'Fuel transaction not found'), FuelErrorCode.notFound);
    });

    test('409 messages', () {
      expect(
        map(409, 'No station exists within 10 meters of this location'),
        FuelErrorCode.notAtStation,
      );
      expect(
        map(409, 'A car with this license plate already exists'),
        FuelErrorCode.plateTaken,
      );
      expect(
        map(
          409,
          'The car changed owner during verification',
          op: FuelOperation.complete,
        ),
        FuelErrorCode.sessionExpired,
      );
      expect(
        map(409, 'Car fuel type is not configured'),
        FuelErrorCode.carIncomplete,
      );
      expect(
        map(409, 'Car tank capacity is not configured'),
        FuelErrorCode.carIncomplete,
      );
      expect(
        map(409, 'This car already has an active verification session'),
        FuelErrorCode.carBusy,
      );
      expect(
        map(409, 'Payment verification step is out of order'),
        FuelErrorCode.stepOutOfOrder,
      );
      expect(
        map(409, 'Payment verification is already complete'),
        FuelErrorCode.stepOutOfOrder,
      );
      expect(
        map(409, 'Required verification evidence is missing'),
        FuelErrorCode.stepOutOfOrder,
      );
    });

    test('410 is sessionExpired', () {
      expect(
        map(410, 'Payment verification session expired'),
        FuelErrorCode.sessionExpired,
      );
    });

    test('invitation 409 and 410 (API.md §8)', () {
      const op = FuelOperation.invitation;
      expect(
        map(409, 'Driver invitation already accepted', op: op),
        FuelErrorCode.inviteAnswered,
      );
      expect(
        map(409, 'Driver invitation already rejected', op: op),
        FuelErrorCode.inviteAnswered,
      );
      expect(
        map(409, 'Car has a new owner, invitation is stale', op: op),
        FuelErrorCode.inviteAnswered,
      );
      expect(
        map(409, 'A pending invitation already exists', op: op),
        FuelErrorCode.inviteExists,
      );
      expect(
        map(409, 'Driver is already assigned to this car', op: op),
        FuelErrorCode.inviteExists,
      );
      expect(
        map(410, 'Driver invitation has expired', op: op),
        FuelErrorCode.inviteAnswered,
      );
    });

    test('400 image, tank level, checkout and plain validation', () {
      expect(map(400, 'Image file is required'), FuelErrorCode.imageRejected);
      expect(
        map(400, 'Unsupported image type: image/gif'),
        FuelErrorCode.imageRejected,
      );
      expect(
        map(400, 'File content does not match a supported image type'),
        FuelErrorCode.imageRejected,
      );
      expect(map(400, 'File too large'), FuelErrorCode.imageRejected);
      expect(
        map(
          400,
          'Current tank level cannot exceed the car tank capacity of 60 liters',
        ),
        FuelErrorCode.tankLevelTooHigh,
      );
      expect(
        map(400, 'An email address is required to start an EdfaPay checkout'),
        FuelErrorCode.checkoutEmailRequired,
      );
      expect(
        map(
          400,
          'A name and phone number are required to start an EdfaPay checkout',
        ),
        FuelErrorCode.checkoutProfileIncomplete,
      );
      expect(map(400, 'liters must be a number'), FuelErrorCode.invalidInput);
    });

    test('502 and 503', () {
      final uncertain = FuelErrorMapper.fromResponse(502, {
        'success': false,
        'error': 'Bad Gateway',
        'message': {
          'message':
              'EdfaPay checkout outcome is unknown; check the payment status',
          'paymentId': 'pay-1',
        },
      }, op: FuelOperation.checkout);
      expect(uncertain.code, FuelErrorCode.checkoutUncertain);
      expect(uncertain.paymentId, 'pay-1');
      expect(
        map(
          502,
          'EdfaPay rejected checkout initialization',
          op: FuelOperation.checkout,
        ),
        FuelErrorCode.checkoutUnavailable,
      );
      expect(
        map(
          503,
          'EdfaPay checkout is not configured',
          op: FuelOperation.checkout,
        ),
        FuelErrorCode.checkoutUnavailable,
      );
      expect(
        map(503, 'Fuel price is not configured for this fuel type'),
        FuelErrorCode.pricesUnavailable,
      );
    });
  });

  group('B-09 codes', () {
    test('the code wins over the message', () {
      expect(
        map(409, 'anything', error: 'FUEL_CAR_SESSION_ACTIVE'),
        FuelErrorCode.carBusy,
      );
      expect(
        map(
          409,
          'This car already has an active verification session',
          error: 'FUEL_STATION_INACTIVE',
        ),
        FuelErrorCode.stationInactive,
      );
      expect(
        map(409, 'x', error: 'FUEL_PLATE_TAKEN'),
        FuelErrorCode.plateTaken,
      );
      expect(
        map(409, 'x', error: 'FUEL_INVITE_EXISTS'),
        FuelErrorCode.inviteExists,
      );
      expect(
        map(410, 'x', error: 'FUEL_SESSION_EXPIRED'),
        FuelErrorCode.sessionExpired,
      );
      expect(
        map(400, 'x', error: 'FUEL_IMAGE_INVALID'),
        FuelErrorCode.imageRejected,
      );
      expect(
        map(503, 'x', error: 'FUEL_PRICES_UNAVAILABLE'),
        FuelErrorCode.pricesUnavailable,
      );
      expect(
        map(
          503,
          'Fuel payments are not available yet',
          op: FuelOperation.start,
          error: 'FUEL_PAYMENTS_UNAVAILABLE',
        ),
        FuelErrorCode.checkoutUnavailable,
      );
    });

    test('FUEL_CAR_NOT_FOUND only means tagNotLinked on start', () {
      expect(
        map(
          404,
          'Car not found',
          op: FuelOperation.start,
          error: 'FUEL_CAR_NOT_FOUND',
        ),
        FuelErrorCode.tagNotLinked,
      );
      expect(
        map(
          404,
          'Car not found',
          op: FuelOperation.complete,
          error: 'FUEL_CAR_NOT_FOUND',
        ),
        FuelErrorCode.notFound,
      );
    });

    test('generic Nest names are ignored', () {
      expect(
        map(
          409,
          'A car with this license plate already exists',
          error: 'Conflict',
        ),
        FuelErrorCode.plateTaken,
      );
      expect(
        map(404, 'Payment verification not found', error: 'Not Found'),
        FuelErrorCode.notFound,
      );
    });
  });

  test('message can be a string list', () {
    final f = FuelErrorMapper.fromResponse(400, {
      'success': false,
      'error': 'Bad Request',
      'message': ['lat must not be greater than 90', 'lng must be a number'],
    });
    expect(f.code, FuelErrorCode.invalidInput);
    expect(f.message, contains('lat must not be greater than 90'));
  });

  group('Dio exceptions', () {
    final req = RequestOptions(path: '/x');

    test('connection problems are offline', () {
      for (final type in [
        DioExceptionType.connectionError,
        DioExceptionType.connectionTimeout,
        DioExceptionType.sendTimeout,
        DioExceptionType.receiveTimeout,
      ]) {
        expect(
          FuelErrorMapper.fromDio(
            DioException(requestOptions: req, type: type),
          ).code,
          FuelErrorCode.offline,
        );
      }
    });

    test('SocketException is offline', () {
      expect(
        FuelErrorMapper.fromDio(
          DioException(
            requestOptions: req,
            type: DioExceptionType.unknown,
            error: const SocketException('down'),
          ),
        ).code,
        FuelErrorCode.offline,
      );
    });

    test('anything else is unknown', () {
      expect(
        FuelErrorMapper.fromDio(
          DioException(requestOptions: req, type: DioExceptionType.cancel),
        ).code,
        FuelErrorCode.unknown,
      );
      expect(map(500, 'boom'), FuelErrorCode.unknown);
    });

    test('a bad response goes through the status mapping', () {
      final e = DioException(
        requestOptions: req,
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: req,
          statusCode: 410,
          data: body('Payment verification session expired', error: 'Gone'),
        ),
      );
      expect(
        FuelErrorMapper.fromDio(e, op: FuelOperation.step).code,
        FuelErrorCode.sessionExpired,
      );
    });
  });
}
