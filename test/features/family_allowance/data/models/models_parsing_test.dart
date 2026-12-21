import 'package:ciro_chat_app/features/family_allowance/data/models/activity_item_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/allowance_request_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/allowance_settings_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/child_list_item_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/child_summary_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/family_state_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/json_read.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/link_code_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/wallet_balance_model.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/activity_item.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/allowance_request.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/child_summary.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/family_role.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/link_code.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/money.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/spending_category.dart';
import 'package:flutter_test/flutter_test.dart';

/// Socket.IO hands nested payloads over as `Map<dynamic, dynamic>`; every
/// fixture here mirrors that shape so the models prove the IV-A rule.
Map<dynamic, dynamic> requestFixture({String status = 'pending'}) =>
    <dynamic, dynamic>{
      'id': 'req1',
      'childId': 'c1',
      'childName': 'Sara',
      'amountHalalas': 5000,
      'currency': 'SAR',
      'reason': 'food',
      'source': 'watch',
      'status': status,
      'approvedAmountHalalas': null,
      'parentNote': null,
      'createdAt': '2026-11-18T09:00:00.000Z',
      'expiresAt': '2026-11-19T09:00:00.000Z',
      'resolvedAt': null,
      'exceedsPerPurchaseMax': true,
    };

Map<dynamic, dynamic> summaryFixture({int rev = 42}) => <dynamic, dynamic>{
  'childId': 'c1',
  'childName': 'Sara',
  'rev': rev,
  'currency': 'SAR',
  'balanceHalalas': 17500,
  'spentTodayHalalas': 2500,
  'effectiveDailyLimitHalalas': 5000,
  'availableTodayHalalas': 2500,
  'spentThisMonthHalalas': 12500,
  'allowancePaidThisMonthHalalas': 30000,
  'leftThisMonthHalalas': 17500,
  'allowanceWindow': <dynamic, dynamic>{
    'from': '2026-11-15',
    'to': '2026-12-14',
  },
  'cardStatus': 'active',
  'pendingRequest': requestFixture(),
  'lastResolvedRequest': null,
  'failedPayout': <dynamic, dynamic>{
    'payoutId': 'p1',
    'month': '2026-11',
    'amountHalalas': 30000,
    'failureReason': 'SERVICE_UNAVAILABLE',
    'payableUntil': '2026-12-15',
  },
  'limits': <dynamic, dynamic>{
    'dailyLimitHalalas': 5000,
    'perPurchaseMaxHalalas': 3000,
    'maxRequestHalalas': 50000,
  },
  'nextDay': <dynamic, dynamic>{
    'startsAt': '2026-11-18T21:00:00.000Z',
    'availableTodayHalalas': 5000,
  },
  'updatedAt': '2026-11-18T15:04:05.000Z',
};

Map<dynamic, dynamic> activityFixture() => <dynamic, dynamic>{
  'id': 'tx1',
  'occurredAt': '2026-11-18T09:12:00.000Z',
  'kind': 'purchase_declined',
  'direction': 'none',
  'amountHalalas': 3000,
  'currency': 'SAR',
  'merchantName': 'Toy Store',
  'category': 'gaming',
  'declineReason': 'OVER_DAILY_LIMIT',
  'requestId': null,
  'payoutId': null,
  'note': null,
  'initiator': 'child',
};

void main() {
  group('ChildSummaryModel', () {
    test(
      'parses a socket allowanceUpdated payload with nested dynamic maps',
      () {
        final payload = <dynamic, dynamic>{
          'childId': 'c1',
          'rev': 42,
          'reason': 'purchase',
          'summary': summaryFixture(),
        };
        final summary = ChildSummaryModel.fromJson(
          readMap(payload['summary'])!,
        );

        expect(summary.childId, 'c1');
        expect(summary.rev, 42);
        expect(summary.balance, const Money(17500));
        expect(summary.availableToday, const Money(2500));
        expect(summary.leftThisMonth, const Money(17500));
        expect(
          summary.allowanceWindow,
          const AllowanceWindow(from: '2026-11-15', to: '2026-12-14'),
        );
        expect(summary.cardStatus, CardStatus.active);
        expect(summary.pendingRequest?.id, 'req1');
        expect(summary.pendingRequest?.source, RequestSource.watch);
        expect(
          summary.failedPayout?.failureReason,
          PayoutFailureReason.serviceUnavailable,
        );
        expect(summary.limits.maxRequest, const Money(50000));
        expect(summary.nextDay?.startsAt, DateTime.utc(2026, 11, 18, 21));
        expect(summary.updatedAt, DateTime.utc(2026, 11, 18, 15, 4, 5));
      },
    );

    test('nulls and unknown enum values fall back safely', () {
      final summary = ChildSummaryModel.fromJson(<String, dynamic>{
        'childId': 'c1',
        'rev': null,
        'cardStatus': 'melted',
        'pendingRequest': null,
        'limits': null,
        'nextDay': null,
        'allowanceWindow': 'not-a-map',
      });
      expect(summary.rev, 0);
      expect(summary.balance, Money.zero);
      expect(summary.cardStatus, CardStatus.inactive);
      expect(summary.pendingRequest, isNull);
      expect(summary.limits, AllowanceLimits.empty);
      expect(summary.nextDay, isNull);
      expect(summary.allowanceWindow, isNull);
    });

    test('round-trips through the DB map', () {
      final model = ChildSummaryModel.fromJson(
        Map<String, dynamic>.from(summaryFixture()),
        syncedAt: DateTime.utc(2026, 11, 18, 16),
      );
      final row = model.toDbMap();
      expect(row['rev'], 42);
      final back = ChildSummaryModel.fromDbMap(row)!;
      expect(back, model);
    });
  });

  group('ChildListItemModel', () {
    test('parses REST list items and merges a newer summary', () {
      final item = ChildListItemModel.fromJson(<String, dynamic>{
        'childId': 'c1',
        'name': 'Sara',
        'phoneNumber': '+966500000000',
        'avatarUrl': '',
        'rev': 41,
        'balanceHalalas': 100,
        'spentTodayHalalas': 0,
        'currency': 'SAR',
        'cardStatus': 'paused',
        'hasPendingRequest': false,
      });
      expect(item.avatarUrl, isNull);
      expect(item.cardStatus, CardStatus.paused);

      final merged = ChildListItemModel.mergeSummary(
        item,
        ChildSummaryModel.fromJson(Map<String, dynamic>.from(summaryFixture())),
      );
      expect(merged.rev, 42);
      expect(merged.balance, const Money(17500));
      expect(merged.hasPendingRequest, isTrue);
      expect(merged.phoneNumber, '+966500000000');
      expect(ChildListItemModel.fromDbMap(merged.toDbMap()), merged);
    });
  });

  group('AllowanceSettingsModel', () {
    test(
      'parses settings, drops unknown and always-blocked categories from blocked list',
      () {
        final settings = AllowanceSettingsModel.fromJson(<String, dynamic>{
          'childId': 'c1',
          'monthlyAmountHalalas': 30000,
          'payoutDay': 31,
          'dailyLimitHalalas': 5000,
          'perPurchaseMaxHalalas': 3000,
          'blockedCategories': <dynamic>['gaming', 'gambling', 'spaceships'],
          'alwaysBlockedCategories': <dynamic>[
            'gambling',
            'alcohol_tobacco',
            'adult',
          ],
          'purchaseNotifications': false,
          'nextPayoutDate': '2026-11-30',
          'currency': 'SAR',
          'updatedAt': '2026-11-18T10:00:00.000Z',
        });
        expect(settings.blockedCategories, [SpendingCategory.gaming]);
        expect(
          settings.alwaysBlockedCategories,
          SpendingCategory.alwaysBlocked,
        );
        expect(settings.purchaseNotifications, isFalse);
        expect(settings.toRequestJson(), {
          'monthlyAmountHalalas': 30000,
          'payoutDay': 31,
          'dailyLimitHalalas': 5000,
          'perPurchaseMaxHalalas': 3000,
          'blockedCategories': ['gaming'],
          'purchaseNotifications': false,
        });
        expect(AllowanceSettingsModel.fromDbMap(settings.toDbMap()), settings);
      },
    );

    test('missing values use safe defaults', () {
      final settings = AllowanceSettingsModel.fromJson(<String, dynamic>{
        'childId': 'c1',
      });
      expect(settings.payoutDay, 1);
      expect(settings.purchaseNotifications, isTrue);
      expect(settings.alwaysBlockedCategories, SpendingCategory.alwaysBlocked);
    });
  });

  group('ActivityItemModel', () {
    test('parses a socket transaction with decline reason and round-trips', () {
      final item = ActivityItemModel.fromJson(
        readMap(activityFixture())!,
        childId: 'c1',
      );
      expect(item.kind, ActivityKind.purchaseDeclined);
      expect(item.direction, MoneyDirection.none);
      expect(item.declineReason, DeclineReason.overDailyLimit);
      expect(item.category, SpendingCategory.gaming);
      expect(item.childId, 'c1');
      expect(ActivityItemModel.fromDbMap(item.toDbMap()), item);
    });

    test('unknown kind and reason do not throw', () {
      final item = ActivityItemModel.fromJson(<String, dynamic>{
        'id': 'x',
        'kind': 'teleport',
        'direction': 'sideways',
        'declineReason': 'MOON_PHASE',
      }, childId: 'c1');
      expect(item.kind, isNull);
      expect(item.direction, MoneyDirection.none);
      expect(item.declineReason, DeclineReason.serviceUnavailable);
    });
  });

  group('AllowanceRequestModel', () {
    test('parses a request payload and round-trips through the DB', () {
      final payload = <dynamic, dynamic>{
        'childId': 'c1',
        'rev': 45,
        'request': requestFixture(status: 'partially_approved')
          ..['approvedAmountHalalas'] = 2000
          ..['parentNote'] = 'Use it for lunch',
      };
      final request = AllowanceRequestModel.fromJson(
        readMap(payload['request'])!,
      );
      expect(request.status, RequestStatus.partiallyApproved);
      expect(request.approvedAmount, const Money(2000));
      expect(request.parentNote, 'Use it for lunch');
      expect(request.exceedsPerPurchaseMax, isTrue);
      expect(AllowanceRequestModel.fromDbMap(request.toDbMap()), request);
    });

    test('unknown status and reason fall back', () {
      final request = AllowanceRequestModel.fromJson(<String, dynamic>{
        'id': 'r',
        'status': 'vaporized',
        'reason': 'candy',
        'source': null,
      });
      expect(request.status, RequestStatus.pending);
      expect(request.reason, RequestReason.other);
      expect(request.source, RequestSource.phone);
    });
  });

  group('FamilyStateModel', () {
    test('parses GET /family/me for a parent', () {
      final state = FamilyStateModel.fromJson(<String, dynamic>{
        'role': 'parent',
        'parent': null,
        'children': <dynamic>[
          <dynamic, dynamic>{
            'childId': 'c1',
            'name': 'Sara',
            'rev': 1,
            'cardStatus': 'active',
          },
          'garbage',
        ],
      });
      expect(state.role, FamilyRole.parent);
      expect(state.children.single.childId, 'c1');
    });

    test('parses a child with a parent and survives an unknown role', () {
      final child = FamilyStateModel.fromJson(<String, dynamic>{
        'role': 'child',
        'parent': <dynamic, dynamic>{
          'id': 'p1',
          'name': 'Mona',
          'avatarUrl': 'a.png',
        },
        'children': null,
      });
      expect(
        child.parent,
        const FamilyMember(id: 'p1', name: 'Mona', avatarUrl: 'a.png'),
      );
      expect(child.children, isEmpty);
      final back = FamilyStateModel.fromDbMap(child.toDbMap(), const []);
      expect(back.role, FamilyRole.child);
      expect(back.parent?.name, 'Mona');

      expect(
        FamilyStateModel.fromJson(<String, dynamic>{'role': 'admin'}).role,
        FamilyRole.none,
      );
      expect(FamilyStateModel.fromDbMap(null, const []).role, FamilyRole.none);
    });
  });

  group('LinkCodeModel', () {
    test('parses create and current-code responses', () {
      final created = LinkCodeModel.fromJson(<String, dynamic>{
        'code': 'abc_DEF-123',
        'qrPayload': 'cirochat://family/link?c=abc_DEF-123',
        'expiresAt': '2026-11-18T10:10:00.000Z',
      });
      expect(created.state, LinkCodeState.issued);
      expect(created.claimedBy, isNull);

      final current = LinkCodeModel.fromJson(<String, dynamic>{
        'code': 'abc',
        'state': 'claimed',
        'expiresAt': '2026-11-18T10:10:00.000Z',
        'child': <dynamic, dynamic>{
          'id': 'c1',
          'name': 'Sara',
          'phoneNumber': '+9665',
        },
      });
      expect(current.state, LinkCodeState.claimed);
      expect(
        current.claimedBy,
        const FamilyMember(id: 'c1', name: 'Sara', phone: '+9665'),
      );
      expect(current.qrPayload, 'cirochat://family/link?c=abc');
    });

    test('reads only cirochat family link payloads', () {
      expect(
        LinkCodeModel.codeFromQrPayload('cirochat://family/link?c=Ab_9-z'),
        'Ab_9-z',
      );
      expect(
        LinkCodeModel.codeFromQrPayload('https://evil.example/link?c=abc'),
        isNull,
      );
      expect(
        LinkCodeModel.codeFromQrPayload('cirochat://family/other?c=abc'),
        isNull,
      );
      expect(LinkCodeModel.codeFromQrPayload('cirochat://family/link'), isNull);
      expect(
        LinkCodeModel.codeFromQrPayload('cirochat://family/link?c=a%20b'),
        isNull,
      );
      expect(LinkCodeModel.codeFromQrPayload(null), isNull);
    });

    test('parses the familyLinkClaimed socket payload', () {
      final claim = LinkClaimModel.fromJson(
        Map<String, dynamic>.from(<dynamic, dynamic>{
          'child': <dynamic, dynamic>{
            'id': 'c1',
            'name': 'Sara',
            'phoneNumber': '+9665',
          },
          'expiresAt': '2026-11-18T10:10:00.000Z',
        }),
      );
      expect(claim?.child.name, 'Sara');
      expect(LinkClaimModel.fromJson(<String, dynamic>{'child': 'x'}), isNull);
    });

    test('parses a link preview', () {
      final preview = LinkPreviewModel.fromJson(<String, dynamic>{
        'parent': <dynamic, dynamic>{'name': 'Mona', 'avatarUrl': null},
        'expiresAt': '2026-11-18T10:10:00.000Z',
      });
      expect(preview.parentName, 'Mona');
      expect(preview.parentAvatarUrl, isNull);
    });
  });

  group('WalletBalanceModel', () {
    test('parses GET /wallet/me and round-trips', () {
      final wallet = WalletBalanceModel.fromJson(<String, dynamic>{
        'accountId': 'acc1',
        'balanceHalalas': 123456,
        'currency': 'SAR',
        'frozen': false,
      }, syncedAt: DateTime.utc(2026, 11, 18));
      expect(wallet.balance, const Money(123456));
      expect(WalletBalanceModel.fromDbMap(wallet.toDbMap()), wallet);
    });
  });

  group('Money', () {
    test('parses up to 2 decimals without floating point', () {
      expect(Money.tryParse('25'), const Money(2500));
      expect(Money.tryParse('25.5'), const Money(2550));
      expect(Money.tryParse('25.05'), const Money(2505));
      expect(Money.tryParse('0.01'), const Money(1));
      expect(Money.tryParse('٢٥٫٥٠'), const Money(2550));
      expect(Money.tryParse('25.555'), isNull);
      expect(Money.tryParse('-5'), isNull);
      expect(Money.tryParse('1e3'), isNull);
      expect(Money.tryParse(''), isNull);
      expect(Money.tryParse('12345678'), isNull);
      expect(const Money(2505).toInputString(), '25.05');
    });
  });
}
