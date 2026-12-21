import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/activity_page_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/json_read.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/request_models.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/allowance_request.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/money.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

import 'models_parsing_test.dart'
    show activityFixture, requestFixture, summaryFixture;

void main() {
  group('ActivityPageModel', () {
    test(
      'parses items, takes the child id from the context and keeps the cursor',
      () {
        final page = ActivityPageModel.fromJson(
          Map<String, dynamic>.from(<dynamic, dynamic>{
            'items': <dynamic>[activityFixture()],
            'nextCursor': 'abc',
          }),
          childId: 'c9',
        );
        expect(page.items.single.childId, 'c9');
        expect(page.items.single.declineReason!.wireName, 'OVER_DAILY_LIMIT');
        expect(page.nextCursor, 'abc');
        expect(page.hasMore, isTrue);
      },
    );

    test('the last page has a null cursor and no more', () {
      final page = ActivityPageModel.fromJson({
        'items': <dynamic>[],
        'nextCursor': null,
      }, childId: 'c1');
      expect(page.items, isEmpty);
      expect(page.hasMore, isFalse);
    });

    test('a missing items list is an empty page, not a crash', () {
      expect(
        ActivityPageModel.fromJson(const {}, childId: 'c1').items,
        isEmpty,
      );
    });
  });

  group('RequestPageModel and ApproveResultModel', () {
    test('a page of requests parses all six statuses', () {
      final statuses = [
        'pending',
        'approved',
        'partially_approved',
        'declined',
        'expired',
        'cancelled',
      ];
      final page = RequestPageModel.fromJson(
        Map<String, dynamic>.from(<dynamic, dynamic>{
          'items': [for (final s in statuses) requestFixture(status: s)],
          'nextCursor': null,
        }),
      );
      expect(page.items.map((r) => r.status.wireName), statuses);
      expect(page.items.first.amount, const Money(5000));
    });

    test(
      'approve result parses { request, summary } with nested dynamic maps',
      () {
        final result = ApproveResultModel.fromJson(
          Map<String, dynamic>.from(<dynamic, dynamic>{
            'request': requestFixture(status: 'partially_approved')
              ..['approvedAmountHalalas'] = 2000
              ..['parentNote'] = 'Use it for lunch',
            'summary': summaryFixture(),
          }),
        );
        expect(result.request.status, RequestStatus.partiallyApproved);
        expect(result.request.approvedAmount, const Money(2000));
        expect(result.request.parentNote, 'Use it for lunch');
        expect(result.summary.childId, 'c1');
      },
    );

    test('an approve response without a summary is a format error', () {
      expect(
        () => ApproveResultModel.fromJson({
          'request': Map<String, dynamic>.from(requestFixture()),
        }),
        throwsFormatException,
      );
    });
  });

  group('ServerFailure carries the envelope data (409 bodies)', () {
    final body = <String, dynamic>{
      'success': false,
      'error': 'REQUEST_ALREADY_PENDING',
      'message': 'A request is already pending',
      'statusCode': 409,
      'data': <String, dynamic>{
        'pending': Map<String, dynamic>.from(requestFixture()),
      },
    };

    test('from a decoded body', () {
      final failure = ServerFailure.fromResponse(409, body);
      expect(failure.code, 'REQUEST_ALREADY_PENDING');
      expect(failure.statusCode, 409);
      expect(requestFromFailureData(failure.data, 'pending')!.id, 'req1');
    });

    test(
      'from a Dio response, with the nested map arriving as Map<dynamic, dynamic>',
      () {
        final response = Response<dynamic>(
          requestOptions: RequestOptions(path: '/allowance-requests'),
          statusCode: 409,
          data: <dynamic, dynamic>{
            'success': false,
            'error': 'REQUEST_ALREADY_RESOLVED',
            'data': <dynamic, dynamic>{
              'request': requestFixture(status: 'approved'),
            },
          },
        );
        final failure = ServerFailure.fromResponse(409, response);
        expect(failure.code, 'REQUEST_ALREADY_RESOLVED');
        expect(
          requestFromFailureData(failure.data, 'request')!.status,
          RequestStatus.approved,
        );
      },
    );

    test('without data it is null, and equality includes it', () {
      final plain = ServerFailure.fromResponse(409, {'error': 'X'});
      expect(plain.data, isNull);
      expect(plain, isNot(equals(ServerFailure.fromResponse(409, body))));
    });

    test('requestFromFailureData tolerates missing or malformed data', () {
      expect(requestFromFailureData(null, 'pending'), isNull);
      expect(
        requestFromFailureData(const {'pending': 'nope'}, 'pending'),
        isNull,
      );
      expect(requestFromFailureData(const {}, 'request'), isNull);
      expect(readMap('x'), isNull);
    });
  });
}
