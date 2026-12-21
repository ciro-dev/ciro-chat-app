import 'package:ciro_chat_app/features/family_allowance/data/models/money_move_models.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/simulation_models.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/activity_item.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/child_summary.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/money.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/simulation.dart';
import 'package:flutter_test/flutter_test.dart';

/// Nested maps are `Map<dynamic, dynamic>`, as socket payloads and decoded
/// JSON arrive, to keep proving the IV-A parsing rule for the new models.
Map<dynamic, dynamic> summaryFixture({int rev = 7, int balance = 15000}) =>
    <dynamic, dynamic>{
      'childId': 'c1',
      'childName': 'Sara',
      'rev': rev,
      'currency': 'SAR',
      'balanceHalalas': balance,
      'spentTodayHalalas': 0,
      'effectiveDailyLimitHalalas': 5000,
      'availableTodayHalalas': 5000,
      'spentThisMonthHalalas': 0,
      'allowancePaidThisMonthHalalas': 0,
      'leftThisMonthHalalas': 0,
      'cardStatus': 'paused',
      'limits': <dynamic, dynamic>{
        'dailyLimitHalalas': 5000,
        'perPurchaseMaxHalalas': 3000,
        'maxRequestHalalas': 50000,
      },
      'updatedAt': '2026-11-18T15:04:05.000Z',
    };

void main() {
  group('MoneyMoveResultModel', () {
    test('parses a top-up / pull-back response', () {
      final model = MoneyMoveResultModel.fromJson(<String, dynamic>{
        'entryId': 'e1',
        'parentBalanceHalalas': 10000,
        'summary': summaryFixture(),
      });
      expect(model.entryId, 'e1');
      expect(model.parentBalance, const Money(10000));
      expect(model.summary.balance, const Money(15000));
      expect(model.summary.rev, 7);
      expect(model.summary.cardStatus, CardStatus.paused);
    });

    test(
      'a response without a summary is rejected instead of cached half-empty',
      () {
        expect(
          () => MoneyMoveResultModel.fromJson(<String, dynamic>{
            'entryId': 'e1',
            'parentBalanceHalalas': 1,
          }),
          throwsFormatException,
        );
      },
    );

    test('money stays integer halalas even when the JSON carries a double', () {
      final model = MoneyMoveResultModel.fromJson(<String, dynamic>{
        'entryId': 'e1',
        'parentBalanceHalalas': 2500.0,
        'summary': summaryFixture(),
      });
      expect(model.parentBalance.halalas, 2500);
    });
  });

  group('PayNowResultModel', () {
    test('parses payout and summary', () {
      final model = PayNowResultModel.fromJson(<String, dynamic>{
        'payout': <dynamic, dynamic>{
          'id': 'p1',
          'month': '2026-11',
          'status': 'paid_late',
          'amountHalalas': 30000,
        },
        'summary': summaryFixture(rev: 9),
      });
      expect(model.payoutId, 'p1');
      expect(model.month, '2026-11');
      expect(model.status, 'paid_late');
      expect(model.amount, const Money(30000));
      expect(model.summary.rev, 9);
    });
  });

  group('CardInfoModel', () {
    test('parses a card and falls back to inactive for an unknown status', () {
      final card = CardInfoModel.fromJson(<String, dynamic>{
        'cardId': 'k1',
        'last4': '4242',
        'status': 'paused',
        'provider': 'stub',
      });
      expect(card.status, CardStatus.paused);
      expect(card.last4, '4242');
      expect(
        CardInfoModel.fromJson(<String, dynamic>{
          'cardId': 'k',
          'last4': '1',
          'status': 'weird',
          'provider': 'x',
        }).status,
        CardStatus.inactive,
      );
    });
  });

  group('simulation models', () {
    test('an approved purchase', () {
      final model = SimulatedPurchaseModel.fromJson(<String, dynamic>{
        'transactionId': 't1',
        'outcome': 'approved',
        'declineReason': null,
        'summary': summaryFixture(),
      });
      expect(model.approved, isTrue);
      expect(model.declineReason, isNull);
      expect(model.summary?.balance, const Money(15000));
    });

    test(
      'a declined purchase keeps its reason; an unknown reason maps to service unavailable',
      () {
        expect(
          SimulatedPurchaseModel.fromJson(<String, dynamic>{
            'transactionId': 't2',
            'outcome': 'declined',
            'declineReason': 'OVER_DAILY_LIMIT',
          }).declineReason,
          DeclineReason.overDailyLimit,
        );
        expect(
          SimulatedPurchaseModel.fromJson(<String, dynamic>{
            'transactionId': 't3',
            'outcome': 'declined',
            'declineReason': 'SOMETHING_NEW',
          }).declineReason,
          DeclineReason.serviceUnavailable,
        );
      },
    );

    test('a refund records who was credited', () {
      expect(
        SimulatedRefundModel.fromJson(<String, dynamic>{
          'transactionId': 'r1',
          'creditedTo': 'former_parent',
        }).creditedTo,
        RefundRecipient.formerParent,
      );
      expect(
        SimulatedRefundModel.fromJson(<String, dynamic>{
          'transactionId': 'r2',
          'creditedTo': 'child',
        }).creditedTo,
        RefundRecipient.child,
      );
    });

    test('a parent top-up and a job run', () {
      final top = ParentTopUpModel.fromJson(<String, dynamic>{
        'entryId': 'e',
        'balanceHalalas': 12000,
      });
      expect(top.balance, const Money(12000));
      final run = JobRunModel.fromJson('payouts', <String, dynamic>{
        'processed': 3,
      });
      expect(run.job, 'payouts');
      expect(run.processed, 3);
      expect(
        JobRunModel.fromJson('reminders', <String, dynamic>{}).processed,
        0,
      );
    });
  });
}
