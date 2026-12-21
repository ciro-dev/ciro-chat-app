import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/ocr_engine.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/ocr_snapshot.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/photo_check.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/raw_frame.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/bloc/smart_camera_lab_cubit.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/services/car_tag_reader.dart';
import 'package:flutter_test/flutter_test.dart';

import 'capture_test_helpers.dart';

void main() {
  test('percentile uses the nearest rank and handles empty input', () {
    expect(percentile(const [], 0.9), 0);
    expect(percentile(const [5], 0.9), 5);
    expect(percentile([for (var i = 1; i <= 10; i++) i], 0.5), 6);
    expect(percentile([for (var i = 1; i <= 10; i++) i], 0.9), 10);
  });

  test('Export before any lock says nothing was locked', () async {
    final c = SmartCameraLabCubit(
      mockCamera(CallLog()),
      OcrEngineFactory(),
      _FakeTags(null),
    );
    await c.export();
    expect(c.state.error, contains('nothing locked'));
    expect(c.state.exportedTo, isNull);
    await c.close();
  });

  test(
    'Export writes the luma PNG, the photo check and the label (T323)',
    () async {
      final tmp = Directory.systemTemp.createTempSync('lab_export');
      addTearDown(() => tmp.deleteSync(recursive: true));
      final c = SmartCameraLabCubit(
        mockCamera(CallLog()),
        OcrEngineFactory(),
        _FakeTags(null),
      )..exportRoot = (() async => tmp);
      // A 4 × 2 NV21 frame: the Y plane, then the VU rows.
      final y = [10, 20, 30, 40, 50, 60, 70, 80];
      final raw = RawFrame(
        bytes: Uint8List.fromList([...y, 128, 128, 128, 128]),
        width: 4,
        height: 2,
        bytesPerRow: 4,
        format: FrameFormat.nv21,
      );
      const check = PhotoCheckResult(
        suspected: true,
        usablePatches: 6,
        gridPatches: 4,
        bandRatio: 3.5,
      );
      c
        ..debugLocked(
          frame: File('${tmp.path}/locked.jpg')..writeAsBytesSync([0xFF, 0xD8]),
          snapshot: OcrSnapshot(const []),
          raw: raw,
          crop: const IntRect(1, 0, 3, 2),
          check: check,
        )
        ..setRecaptured(true);
      await c.export();
      final dir = Directory(c.state.exportedTo!);
      final expected =
          jsonDecode(File('${dir.path}/expected.json').readAsStringSync())
              as Map<String, dynamic>;
      expect(expected['recaptured'], isTrue);
      final luma = LumaPlane.fromPng(
        File('${dir.path}/frame_luma.png').readAsBytesSync(),
      );
      expect(luma.width, 4);
      expect(luma.height, 2);
      expect(luma.bytes, y);
      final pc =
          jsonDecode(File('${dir.path}/photo_check.json').readAsStringSync())
              as Map<String, dynamic>;
      expect(pc['crop'], {'l': 1, 't': 0, 'r': 3, 'b': 2});
      expect((pc['result'] as Map)['suspected'], isTrue);
      expect((pc['result'] as Map)['gridPatches'], 4);
      await c.close();
    },
  );

  test('Read tag shows the UID, or says nothing was read', () async {
    final c = SmartCameraLabCubit(
      mockCamera(CallLog()),
      OcrEngineFactory(),
      _FakeTags('04A1B2C3'),
    );
    await c.readTag();
    expect(c.state.tagId, '04A1B2C3');
    expect(c.state.readingTag, isFalse);
    await c.close();
    final none = SmartCameraLabCubit(
      mockCamera(CallLog()),
      OcrEngineFactory(),
      _FakeTags(null),
    );
    await none.readTag();
    expect(none.state.tagId, 'no tag read');
    await none.close();
  });
}

class _FakeTags implements CarTagReader {
  _FakeTags(this.id);

  final String? id;

  @override
  Future<TagAvailability> availability() async => TagAvailability.enabled;

  @override
  Future<String?> readTagId() async => id;

  @override
  Future<void> stop() async {}
}
