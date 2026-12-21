import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/core/services/notification_action_service.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/allowance_request_model.dart';
import 'package:ciro_chat_app/features/family_allowance/data/models/child_summary_model.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/allowance_request.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/child_summary.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/money.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/request_outcome.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/repositories/allowance_requests_repository.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class MockRequests extends Mock implements AllowanceRequestsRepository {}

AllowanceRequestModel request({
  String id = 'r1',
  RequestStatus status = RequestStatus.pending,
  int halalas = 5000,
}) => AllowanceRequestModel(
  id: id,
  childId: 'c1',
  childName: 'Sara',
  amount: Money(halalas),
  reason: RequestReason.food,
  source: RequestSource.watch,
  status: status,
  createdAt: DateTime.utc(2026, 11, 18, 9),
  expiresAt: DateTime.utc(2026, 11, 19, 9),
);

ChildSummaryModel summary() => ChildSummaryModel(
  childId: 'c1',
  childName: 'Sara',
  rev: 4,
  balance: const Money(5000),
  spentToday: Money.zero,
  effectiveDailyLimit: const Money(9000),
  availableToday: const Money(5000),
  spentThisMonth: Money.zero,
  allowancePaidThisMonth: Money.zero,
  leftThisMonth: Money.zero,
  cardStatus: CardStatus.active,
  limits: AllowanceLimits.empty,
  updatedAt: DateTime.utc(2026, 11, 18),
);

/// 026 (T198, FR-053, contracts/watch-connectivity.md §3).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() {
    registerFallbackValue(Money.zero);
  });

  const channel = MethodChannel(NotificationActionService.channelName);
  late MockRequests requests;
  late NotificationActionService service;
  late List<String> opened;
  late List<Map<String, String>> buffered;
  late int takeCalls;

  setUp(() {
    requests = MockRequests();
    opened = [];
    buffered = [];
    takeCalls = 0;
    when(
      () => requests.getCachedRequest(any()),
    ).thenAnswer((_) async => request());
    when(
      () => requests.refreshForParent(pending: true),
    ).thenAnswer((_) async => const Right(RequestPage(items: [])));
    when(
      () => requests.approve(any(), any(), note: any(named: 'note')),
    ).thenAnswer(
      (_) async => Right(
        ApproveResult(
          request: request(status: RequestStatus.approved),
          summary: summary(),
        ),
      ),
    );
    when(
      () => requests.decline(any(), note: any(named: 'note')),
    ).thenAnswer((_) async => Right(request(status: RequestStatus.declined)));

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'takePendingActions') {
            takeCalls++;
            final out = List<Map<String, String>>.from(buffered);
            buffered = [];
            return out;
          }
          return null;
        });
    service = NotificationActionService(requests)..navigate = opened.add;
  });

  tearDown(() {
    service.stop();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Map<String, String> action(String id, {String requestId = 'r1'}) => {
    'actionId': id,
    'requestId': requestId,
    'childId': 'c1',
  };

  test(
    'on a cold start takePendingActions runs once after auth and handles what was buffered',
    () async {
      buffered = [action('APPROVE_FULL')];
      await service.start();
      await service
          .start(); // a second start (e.g. a re-login in the same process) does not collect again
      expect(takeCalls, 1);
      verify(
        () => requests.approve('r1', const Money(5000), note: null),
      ).called(1);
    },
  );

  group('APPROVE_FULL', () {
    test('approves the cached request at its own amount', () async {
      await service.handle(
        NotificationAction.fromChannel(action('APPROVE_FULL'))!,
      );
      verify(
        () => requests.approve('r1', const Money(5000), note: null),
      ).called(1);
      expect(opened, isEmpty);
    });

    test(
      'loads the pending list first when the request is not cached yet',
      () async {
        var cached = 0;
        when(
          () => requests.getCachedRequest('r1'),
        ).thenAnswer((_) async => ++cached > 1 ? request(halalas: 7000) : null);
        await service.handle(
          NotificationAction.fromChannel(action('APPROVE_FULL'))!,
        );
        verify(() => requests.refreshForParent(pending: true)).called(1);
        verify(
          () => requests.approve('r1', const Money(7000), note: null),
        ).called(1);
      },
    );

    test(
      'a request that cannot be found even after loading opens the sheet',
      () async {
        when(
          () => requests.getCachedRequest('r1'),
        ).thenAnswer((_) async => null);
        await service.handle(
          NotificationAction.fromChannel(action('APPROVE_FULL'))!,
        );
        verifyNever(
          () => requests.approve(any(), any(), note: any(named: 'note')),
        );
        expect(opened, ['/wallet/children/requests/r1']);
      },
    );
  });

  test('DECLINE declines without a note', () async {
    await service.handle(NotificationAction.fromChannel(action('DECLINE'))!);
    verify(() => requests.decline('r1', note: null)).called(1);
    verifyNever(() => requests.approve(any(), any(), note: any(named: 'note')));
    expect(opened, isEmpty);
  });

  group('409 and other failures open the request sheet', () {
    test(
      'answered elsewhere (409 REQUEST_ALREADY_RESOLVED) opens the sheet to show the current state',
      () async {
        when(
          () => requests.approve(any(), any(), note: any(named: 'note')),
        ).thenAnswer(
          (_) async => Left(
            ServerFailure(
              'x',
              code: 'REQUEST_ALREADY_RESOLVED',
              statusCode: 409,
            ),
          ),
        );
        await service.handle(
          NotificationAction.fromChannel(action('APPROVE_FULL'))!,
        );
        expect(opened, ['/wallet/children/requests/r1']);
      },
    );

    test('a decline that hits a 409 also opens the sheet', () async {
      when(() => requests.decline(any(), note: any(named: 'note'))).thenAnswer(
        (_) async => Left(
          ServerFailure('x', code: 'REQUEST_ALREADY_RESOLVED', statusCode: 409),
        ),
      );
      await service.handle(NotificationAction.fromChannel(action('DECLINE'))!);
      expect(opened, ['/wallet/children/requests/r1']);
    });

    test(
      'insufficient funds opens the sheet, where the message is shown',
      () async {
        when(
          () => requests.approve(any(), any(), note: any(named: 'note')),
        ).thenAnswer(
          (_) async => Left(
            ServerFailure('x', code: 'INSUFFICIENT_FUNDS', statusCode: 409),
          ),
        );
        await service.handle(
          NotificationAction.fromChannel(action('APPROVE_FULL'))!,
        );
        expect(opened, ['/wallet/children/requests/r1']);
      },
    );

    test(
      'an already answered cached request is not answered again: the sheet opens',
      () async {
        when(
          () => requests.getCachedRequest('r1'),
        ).thenAnswer((_) async => request(status: RequestStatus.declined));
        await service.handle(
          NotificationAction.fromChannel(action('APPROVE_FULL'))!,
        );
        verifyNever(
          () => requests.approve(any(), any(), note: any(named: 'note')),
        );
        expect(opened, ['/wallet/children/requests/r1']);
      },
    );

    test(
      'an unexpected exception also ends on the sheet, never a crash',
      () async {
        when(
          () => requests.approve(any(), any(), note: any(named: 'note')),
        ).thenThrow(StateError('boom'));
        await expectLater(
          service.handle(
            NotificationAction.fromChannel(action('APPROVE_FULL'))!,
          ),
          completes,
        );
        expect(opened, ['/wallet/children/requests/r1']);
      },
    );
  });

  test(
    'there is no second biometric prompt: the service has no biometric dependency (iOS already unlocked, FR-014)',
    () {
      // The constructor takes only the repository, so a prompt cannot happen here.
      expect(
        NotificationActionService(requests),
        isA<NotificationActionService>(),
      );
    },
  );

  group('warm app: onAction from the native side', () {
    test('is handled right away', () async {
      await service.start();
      final message = const StandardMethodCodec().encodeMethodCall(
        MethodCall('onAction', action('DECLINE')),
      );
      await TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .handlePlatformMessage(
            NotificationActionService.channelName,
            message,
            (_) {},
          );
      await pumpEventQueue();
      verify(() => requests.decline('r1', note: null)).called(1);
    });
  });

  group('NotificationAction.fromChannel', () {
    test('reads maps from the native side (Map<Object?, Object?>)', () {
      final a = NotificationAction.fromChannel(<Object?, Object?>{
        'actionId': 'APPROVE_FULL',
        'requestId': 'r9',
        'childId': 'c3',
      });
      expect(
        a,
        const NotificationAction(
          actionId: 'APPROVE_FULL',
          requestId: 'r9',
          childId: 'c3',
        ),
      );
    });

    test('ignores unknown actions, missing request ids and non-maps', () {
      expect(
        NotificationAction.fromChannel(<Object?, Object?>{
          'actionId': 'SNOOZE',
          'requestId': 'r1',
        }),
        isNull,
      );
      expect(
        NotificationAction.fromChannel(<Object?, Object?>{
          'actionId': 'DECLINE',
        }),
        isNull,
      );
      expect(NotificationAction.fromChannel('nope'), isNull);
      expect(NotificationAction.fromChannel(null), isNull);
    });
  });

  test(
    'Android: no buffered actions and no action buttons; start is harmless',
    () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
      await expectLater(service.start(), completes);
      expect(opened, isEmpty);
    },
  );
}
