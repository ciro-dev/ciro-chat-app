import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_failure.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/invitations_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fake_drivers_repository.dart';

void main() {
  late FakeDriversRepository drivers;
  late InvitationsCubit cubit;

  setUp(() {
    drivers = FakeDriversRepository();
    cubit = InvitationsCubit(drivers);
  });
  tearDown(() async {
    await cubit.close();
    await drivers.close();
  });

  Future<void> pump() => Future<void>.delayed(Duration.zero);

  test(
    'the pending list is the invitations still waiting for an answer',
    () async {
      await cubit.open();
      drivers.received.add([
        invitation(),
        invitation(id: 'i2', status: InvitationStatus.accepted),
        invitation(id: 'i3', status: InvitationStatus.rejected),
      ]);
      await pump();
      expect(cubit.state.loaded, isTrue);
      expect(cubit.state.pending.map((i) => i.id), ['i1']);
      expect(cubit.state.answered.map((i) => i.id), ['i2', 'i3']);
      expect(drivers.calls, contains('refresh'));
    },
  );

  test('accept goes to the repository and frees the busy flag', () async {
    await cubit.open();
    drivers.received.add([invitation()]);
    await pump();
    await cubit.accept('i1');
    expect(drivers.calls, contains('accept:i1'));
    expect(cubit.state.busyId, isNull);
    expect(cubit.state.error, isNull);
  });

  test('reject goes to the repository', () async {
    await cubit.open();
    await cubit.reject('i1');
    expect(drivers.calls, contains('reject:i1'));
  });

  test('offline shows the error and keeps the invitation', () async {
    await cubit.open();
    drivers.received.add([invitation()]);
    await pump();
    drivers.failure = const FuelFailure(FuelErrorCode.offline);
    await cubit.accept('i1');
    expect(cubit.state.error, FuelErrorCode.offline);
    expect(cubit.state.busyId, isNull);
    expect(cubit.state.pending.length, 1);
  });

  test('an invitation answered elsewhere says so', () async {
    await cubit.open();
    drivers.failure = const FuelFailure(FuelErrorCode.inviteAnswered);
    await cubit.reject('i1');
    expect(cubit.state.error, FuelErrorCode.inviteAnswered);
  });

  test('a failed refresh with no cache shows its error', () async {
    drivers.failure = const FuelFailure(FuelErrorCode.offline);
    await cubit.open();
    expect(cubit.state.refreshError, FuelErrorCode.offline);
    expect(cubit.state.loaded, isTrue);
  });
}
