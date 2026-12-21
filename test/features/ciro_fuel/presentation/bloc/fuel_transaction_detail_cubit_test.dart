import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_transaction.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/readings.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/fuel_transaction_detail_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fake_transactions_repository.dart';

void main() {
  late FakeTransactionsRepository repo;
  late FuelTransactionDetailCubit cubit;

  setUp(() {
    repo = FakeTransactionsRepository();
    cubit = FuelTransactionDetailCubit(repo);
  });
  tearDown(() async {
    await cubit.close();
    await repo.close();
  });

  Future<void> pump() => Future<void>.delayed(Duration.zero);

  FuelTransactionDetail detail({
    Set<CaptureStep> evidence = const {
      CaptureStep.dashboardBefore,
      CaptureStep.pump,
      CaptureStep.dashboardAfter,
    },
    SessionReadings readings = SessionReadings.empty,
  }) => FuelTransactionDetail(evidence: evidence, readings: readings);

  List<EvidenceKind> kinds() => [for (final s in cubit.state.slots) s.kind];

  test('opens, follows the cache and asks the server for the detail', () async {
    await cubit.open('t1');
    repo.one.add(item(t: tx(detail: detail())));
    await pump();
    expect(cubit.state.loaded, isTrue);
    expect(cubit.state.item!.transaction.id, 't1');
    expect(cubit.state.hasDetail, isTrue);
    expect(repo.calls, ['refreshOne:t1']);
  });

  test('all three photos are available when the server holds them', () async {
    await cubit.open('t1');
    repo.one.add(item(t: tx(detail: detail())));
    await pump();
    expect(cubit.state.evidenceAvailable, isTrue);
    expect(kinds(), [
      EvidenceKind.photo,
      EvidenceKind.photo,
      EvidenceKind.photo,
    ]);
    expect(
      [for (final s in cubit.state.slots) s.step],
      [
        CaptureStep.dashboardBefore,
        CaptureStep.pump,
        CaptureStep.dashboardAfter,
      ],
    );
  });

  test('a skipped dashboard photo gets the "skipped" label', () async {
    await cubit.open('t1');
    repo.one.add(
      item(
        t: tx(
          detail: detail(
            evidence: const {CaptureStep.pump, CaptureStep.dashboardAfter},
            readings: SessionReadings(
              beforeSkipped: true,
              skippedBeforeAt: DateTime.utc(2026, 5, 10, 7),
            ),
          ),
        ),
      ),
    );
    await pump();
    expect(kinds(), [
      EvidenceKind.skipped,
      EvidenceKind.photo,
      EvidenceKind.photo,
    ]);
    expect(cubit.state.evidenceAvailable, isTrue);
  });

  test('an owner-entered pump reading has no pump photo', () async {
    await cubit.open('t1');
    repo.one.add(
      item(
        t: tx(
          detail: detail(
            evidence: const {
              CaptureStep.dashboardBefore,
              CaptureStep.dashboardAfter,
            },
            readings: SessionReadings(
              pumpEnteredByOwner: true,
              pumpEnteredAt: DateTime.utc(2026, 5, 10, 8),
            ),
          ),
        ),
      ),
    );
    await pump();
    expect(kinds(), [
      EvidenceKind.photo,
      EvidenceKind.ownerEntered,
      EvidenceKind.photo,
    ]);
  });

  test('a skipped "after" photo is labelled too', () async {
    await cubit.open('t1');
    repo.one.add(
      item(
        t: tx(
          detail: detail(
            evidence: const {CaptureStep.dashboardBefore, CaptureStep.pump},
            readings: SessionReadings(
              afterSkipped: true,
              skippedAfterAt: DateTime.utc(2026, 5, 10, 8),
            ),
          ),
        ),
      ),
    );
    await pump();
    expect(kinds().last, EvidenceKind.skipped);
  });

  test(
    'no detail yet: nothing is available and every slot is "missing"',
    () async {
      await cubit.open('t1');
      repo.one.add(item());
      await pump();
      expect(cubit.state.hasDetail, isFalse);
      expect(cubit.state.evidenceAvailable, isFalse);
      expect(kinds(), everyElement(EvidenceKind.missing));
    },
  );

  test('a detail with no photo is not "available"', () async {
    await cubit.open('t1');
    repo.one.add(
      item(
        t: tx(detail: detail(evidence: const {})),
      ),
    );
    await pump();
    expect(cubit.state.hasDetail, isTrue);
    expect(cubit.state.evidenceAvailable, isFalse);
    expect(kinds(), everyElement(EvidenceKind.missing));
  });

  test('a failed refresh with nothing cached shows the error', () async {
    repo.detailFailure = const FuelFailure(FuelErrorCode.forbidden);
    await cubit.open('t1');
    expect(cubit.state.item, isNull);
    expect(cubit.state.error, FuelErrorCode.forbidden);
    expect(cubit.state.loaded, isTrue);
  });

  test('a failed refresh keeps a cached transaction on screen', () async {
    await cubit.open('t1');
    repo.one.add(item());
    await pump();
    repo.detailFailure = const FuelFailure(FuelErrorCode.offline);
    await cubit.refresh();
    expect(cubit.state.item, isNotNull);
    expect(cubit.state.error, isNull);
  });
}
