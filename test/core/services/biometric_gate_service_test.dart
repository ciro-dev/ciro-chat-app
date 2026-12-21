import 'package:ciro_chat_app/core/services/biometric_gate_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:local_auth/local_auth.dart';
import 'package:mocktail/mocktail.dart';

class MockLocalAuthentication extends Mock implements LocalAuthentication {}

void main() {
  late MockLocalAuthentication auth;
  late BiometricGateService gate;

  setUp(() {
    auth = MockLocalAuthentication();
    gate = BiometricGateService(auth);
    when(() => auth.isDeviceSupported()).thenAnswer((_) async => true);
  });

  void stubAuthenticate(Future<bool> Function() answer) {
    when(
      () => auth.authenticate(
        localizedReason: any(named: 'localizedReason'),
        biometricOnly: any(named: 'biometricOnly'),
        persistAcrossBackgrounding: any(named: 'persistAcrossBackgrounding'),
      ),
    ).thenAnswer((_) => answer());
  }

  test('passed when the user confirms', () async {
    stubAuthenticate(() async => true);
    expect(await gate.confirm('Confirm'), BiometricResult.passed);
  });

  test(
    'allows the passcode fallback (not biometric-only) and sticky auth',
    () async {
      stubAuthenticate(() async => true);
      await gate.confirm('Confirm');
      verify(
        () => auth.authenticate(
          localizedReason: 'Confirm',
          biometricOnly: false,
          persistAcrossBackgrounding: true,
        ),
      ).called(1);
    },
  );

  test('cancelled when the user dismisses the prompt', () async {
    stubAuthenticate(() async => false);
    expect(await gate.confirm('Confirm'), BiometricResult.cancelled);
  });

  test('cancelled when the platform reports a user cancel', () async {
    stubAuthenticate(
      () async => throw const LocalAuthException(
        code: LocalAuthExceptionCode.userCanceled,
      ),
    );
    expect(await gate.confirm('Confirm'), BiometricResult.cancelled);
  });

  test(
    'a device with no biometrics enrolled still passes through the passcode',
    () async {
      when(() => auth.canCheckBiometrics).thenAnswer((_) async => false);
      stubAuthenticate(() async => true);
      expect(await gate.confirm('Confirm'), BiometricResult.passed);
    },
  );

  test('unavailable when the device has no screen lock at all', () async {
    stubAuthenticate(
      () async => throw const LocalAuthException(
        code: LocalAuthExceptionCode.noCredentialsSet,
      ),
    );
    expect(await gate.confirm('Confirm'), BiometricResult.unavailable);
  });

  test('unavailable when the device does not support local auth', () async {
    when(() => auth.isDeviceSupported()).thenAnswer((_) async => false);
    expect(await gate.confirm('Confirm'), BiometricResult.unavailable);
    verifyNever(
      () => auth.authenticate(localizedReason: any(named: 'localizedReason')),
    );
  });
}
