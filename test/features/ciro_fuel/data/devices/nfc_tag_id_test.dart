import 'dart:typed_data';

import 'package:ciro_chat_app/features/ciro_fuel/data/devices/nfc_tag_id.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('7-byte UID → uppercase hex, no separators', () {
    expect(
      nfcTagIdFromBytes(
        Uint8List.fromList([0x04, 0xA2, 0x3B, 0x1C, 0x5D, 0x6E, 0x80]),
      ),
      '04A23B1C5D6E80',
    );
  });

  test('4-byte UID keeps leading zeros', () {
    expect(
      nfcTagIdFromBytes(Uint8List.fromList([0x00, 0x0F, 0xAB, 0x01])),
      '000FAB01',
    );
  });

  test('empty → null', () {
    expect(nfcTagIdFromBytes(Uint8List(0)), isNull);
  });
}
