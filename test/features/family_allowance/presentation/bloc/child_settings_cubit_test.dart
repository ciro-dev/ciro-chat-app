import 'dart:async';

import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/core/services/biometric_gate_service.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/allowance_settings.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/money.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/spending_category.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/repositories/allowance_repository.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/bloc/child_settings_cubit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';

class MockAllowanceRepository extends Mock implements AllowanceRepository {}

class MockBiometricGateService extends Mock implements BiometricGateService {}

void main() {
  const settings = AllowanceSettings(
    childId: 'c1',
    monthlyAmount: Money(30000),
    payoutDay: 15,
    dailyLimit: Money(5000),
    perPurchaseMax: Money(3000),
    blockedCategories: [SpendingCategory.gaming],
    purchaseNotifications: true,
  );

  late MockAllowanceRepository repository;
  late MockBiometricGateService gate;
  late StreamController<AllowanceSettings?> cache;
  late ChildSettingsCubit cubit;

  setUpAll(() => registerFallbackValue(settings));

  setUp(() {
    repository = MockAllowanceRepository();
    gate = MockBiometricGateService();
    cache = StreamController<AllowanceSettings?>();
    when(() => repository.watchSettings('c1')).thenAnswer((_) => cache.stream);
    when(
      () => repository.refreshChildSettings('c1'),
    ).thenAnswer((_) async => const Right(settings));
    cubit = ChildSettingsCubit(repository, gate);
  });

  tearDown(() async {
    await cubit.close();
    await cache.close();
  });

  SettingsDraft draft({
    String monthly = '300',
    String daily = '50',
    String perPurchase = '30',
    int payoutDay = 15,
  }) => SettingsDraft(
    monthly: monthly,
    dailyLimit: daily,
    perPurchaseMax: perPurchase,
    payoutDay: payoutDay,
    blockedCategories: const {
      SpendingCategory.gaming,
      SpendingCategory.shopping,
    },
    purchaseNotifications: false,
  );

  test('loads cached settings and refreshes them', () async {
    cubit.load('c1');
    cache.add(settings);
    await pumpEventQueue();
    expect(cubit.state.status, ChildSettingsStatus.ready);
    expect(cubit.state.settings, settings);
    verify(() => repository.refreshChildSettings('c1')).called(1);
  });

  test(
    'a per-purchase maximum above the daily limit blocks saving (US1-6)',
    () async {
      cubit.load('c1');
      cache.add(settings);
      await pumpEventQueue();

      await cubit.save(
        draft(daily: '20', perPurchase: '25'),
        reason: 'Confirm',
      );

      expect(
        cubit.state.fieldErrors[SettingsField.perPurchaseMax],
        'PER_PURCHASE_ABOVE_DAILY_LIMIT',
      );
      verifyNever(() => gate.confirm(any()));
      verifyNever(() => repository.updateSettings(any()));
    },
  );

  test(
    'amounts with more than 2 decimals or zero limits are rejected',
    () async {
      cubit.load('c1');
      cache.add(settings);
      await pumpEventQueue();

      await cubit.save(
        draft(monthly: '10.555', daily: '0'),
        reason: 'Confirm',
      );

      expect(cubit.state.fieldErrors[SettingsField.monthly], 'invalid');
      expect(cubit.state.fieldErrors[SettingsField.dailyLimit], 'zero');
      verifyNever(() => repository.updateSettings(any()));
    },
  );

  test('a cancelled biometric check makes no network call', () async {
    when(
      () => gate.confirm(any()),
    ).thenAnswer((_) async => BiometricResult.cancelled);
    cubit.load('c1');
    cache.add(settings);
    await pumpEventQueue();

    await cubit.save(draft(), reason: 'Confirm');

    expect(cubit.state.status, ChildSettingsStatus.cancelled);
    verifyNever(() => repository.updateSettings(any()));
  });

  test('a device without a screen lock cannot save', () async {
    when(
      () => gate.confirm(any()),
    ).thenAnswer((_) async => BiometricResult.unavailable);
    cubit.load('c1');
    cache.add(settings);
    await pumpEventQueue();

    await cubit.save(draft(), reason: 'Confirm');

    expect(cubit.state.status, ChildSettingsStatus.failure);
    expect(cubit.state.errorCode, 'BIOMETRIC_UNAVAILABLE');
    verifyNever(() => repository.updateSettings(any()));
  });

  test(
    'a confirmed save sends the parsed settings (the repository upserts the cache)',
    () async {
      when(
        () => gate.confirm(any()),
      ).thenAnswer((_) async => BiometricResult.passed);
      AllowanceSettings? sent;
      when(() => repository.updateSettings(any())).thenAnswer((i) async {
        sent = i.positionalArguments.first as AllowanceSettings;
        return Right(sent!);
      });
      cubit.load('c1');
      cache.add(settings);
      await pumpEventQueue();

      await cubit.save(
        draft(monthly: '250.5', perPurchase: '50'),
        reason: 'Confirm',
      );

      expect(cubit.state.status, ChildSettingsStatus.saved);
      expect(sent!.monthlyAmount, const Money(25050));
      expect(sent!.dailyLimit, const Money(5000));
      expect(sent!.perPurchaseMax, const Money(5000));
      expect(sent!.blockedCategories.toSet(), {
        SpendingCategory.gaming,
        SpendingCategory.shopping,
      });
      expect(sent!.purchaseNotifications, isFalse);
    },
  );

  test('a server error is mapped to its code and nothing is queued', () async {
    when(
      () => gate.confirm(any()),
    ).thenAnswer((_) async => BiometricResult.passed);
    when(() => repository.updateSettings(any())).thenAnswer(
      (_) async => const Left(ServerFailure('offline', code: 'OFFLINE')),
    );
    cubit.load('c1');
    cache.add(settings);
    await pumpEventQueue();

    await cubit.save(draft(), reason: 'Confirm');

    expect(cubit.state.status, ChildSettingsStatus.failure);
    expect(cubit.state.errorCode, 'OFFLINE');
    verify(() => repository.updateSettings(any())).called(1);
  });
}
