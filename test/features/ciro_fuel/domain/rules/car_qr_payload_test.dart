import 'package:ciro_chat_app/features/ciro_fuel/domain/rules/car_qr_payload.dart';
import 'package:flutter_test/flutter_test.dart';

/// The QR code is the car's `nfcId` (API.md §2.4, §5).
void main() {
  test('ciro-fuel:car:<id> is accepted; a hex id is upper-cased', () {
    expect(parseCarQrPayload('ciro-fuel:car:04a23b1c5d6e80'), '04A23B1C5D6E80');
    expect(parseCarQrPayload('CIRO-FUEL:CAR:04A23B1C'), '04A23B1C');
    expect(parseCarQrPayload('  ciro-fuel:car:1a2b3c4d \n'), '1A2B3C4D');
  });

  test('a bare hex id of any length up to 64 is accepted', () {
    expect(parseCarQrPayload('1a2b3c4d'), '1A2B3C4D');
    expect(parseCarQrPayload('04A23B1'), '04A23B1');
    expect(parseCarQrPayload('A' * 64), 'A' * 64);
  });

  test(
    'ids with letters, colons, underscores and dashes go out as printed',
    () {
      expect(parseCarQrPayload('04:A2:3B:1C'), '04:A2:3B:1C');
      expect(parseCarQrPayload('car_tag-7'), 'car_tag-7');
      expect(parseCarQrPayload('ciro-fuel:car:Tag-01'), 'Tag-01');
    },
  );

  test('URLs, long ids, other Ciro codes and other text give null', () {
    for (final s in [
      'https://example.com/car/04A23B1C',
      'A' * 65,
      'ciro-fuel:car:',
      'ciro-fuel:wallet:04A23B1C',
      'hello world',
      '04A2.3B',
      '',
      null,
    ]) {
      expect(parseCarQrPayload(s), isNull, reason: '$s');
    }
  });

  group('ciroCodeMatches (PU-032, R38)', () {
    test('the code on the photo is the start id → true', () {
      expect(ciroCodeMatches('ciro-fuel:car:04a2b1', '04A2B1'), isTrue);
      expect(ciroCodeMatches('04A2B1', '04a2b1'), isTrue);
    });

    test('another car\'s code → false', () {
      expect(ciroCodeMatches('ciro-fuel:car:04a2b2', '04A2B1'), isFalse);
    });

    test('null when either is missing or not a car code', () {
      expect(ciroCodeMatches(null, '04A2B1'), isNull);
      expect(ciroCodeMatches('ciro-fuel:car:04a2b1', null), isNull);
      expect(ciroCodeMatches(null, null), isNull);
      expect(ciroCodeMatches('https://example.com/x', '04A2B1'), isNull);
    });
  });
}
