import 'dart:io';
import 'dart:typed_data';

import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/evidence_encoder.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/raw_frame.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

/// A synthetic NV21 frame: left half dark grey, right half light grey.
RawFrame nv21(int w, int h) {
  final bytes = Uint8List(w * h * 3 ~/ 2);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      bytes[y * w + x] = x < w ~/ 2 ? 40 : 200;
    }
  }
  for (var i = w * h; i < bytes.length; i++) {
    bytes[i] = 128;
  }
  return RawFrame(
    bytes: bytes,
    width: w,
    height: h,
    bytesPerRow: w,
    format: FrameFormat.nv21,
  );
}

RawFrame bgra(int w, int h) {
  final bytes = Uint8List(w * h * 4);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final o = (y * w + x) * 4;
      bytes[o] = 0; // B
      bytes[o + 1] = 0; // G
      bytes[o + 2] = 255; // R
      bytes[o + 3] = 255;
    }
  }
  return RawFrame(
    bytes: bytes,
    width: w,
    height: h,
    bytesPerRow: w * 4,
    format: FrameFormat.bgra8888,
  );
}

bool _containsExif(Uint8List b) {
  for (var i = 0; i + 5 < b.length; i++) {
    if (b[i] == 0x45 &&
        b[i + 1] == 0x78 &&
        b[i + 2] == 0x69 &&
        b[i + 3] == 0x66) {
      return true;
    }
  }
  return false;
}

void main() {
  late Directory tmp;
  const encoder = EvidenceEncoder();

  setUp(() => tmp = Directory.systemTemp.createTempSync('fuel_evidence_test'));
  tearDown(() => tmp.deleteSync(recursive: true));

  test('writes a JPEG with magic bytes and no EXIF', () async {
    final file = await encoder.encode(
      nv21(320, 180),
      rotationDegrees: 0,
      baseDir: tmp,
      sessionId: 's1',
      step: 'dashboard-before',
    );
    final bytes = file.readAsBytesSync();
    expect(bytes.sublist(0, 3), [0xFF, 0xD8, 0xFF]);
    expect(_containsExif(bytes), isFalse);
    final decoded = img.decodeJpg(bytes)!;
    expect((decoded.width, decoded.height), (320, 180));
  });

  test('the long side is at most 1,600 px', () async {
    final file = await encoder.encode(
      nv21(1920, 1080),
      rotationDegrees: 0,
      baseDir: tmp,
      sessionId: 's1',
      step: 'pump',
    );
    final d = img.decodeJpg(file.readAsBytesSync())!;
    expect(d.width, 1600);
    expect(d.height, 900);
  });

  test('width and height swap for a 90° or 270° rotation', () async {
    for (final rot in [90, 270]) {
      final file = await encoder.encode(
        nv21(320, 180),
        rotationDegrees: rot,
        baseDir: tmp,
        sessionId: 's$rot',
        step: 'pump',
      );
      final d = img.decodeJpg(file.readAsBytesSync())!;
      expect((d.width, d.height), (180, 320), reason: 'rotation $rot');
    }
    final file180 = await encoder.encode(
      nv21(320, 180),
      rotationDegrees: 180,
      baseDir: tmp,
      sessionId: 's180',
      step: 'pump',
    );
    final d = img.decodeJpg(file180.readAsBytesSync())!;
    expect((d.width, d.height), (320, 180));
  });

  test('rotating 90° clockwise moves the dark left half to the top', () async {
    final file = await encoder.encode(
      nv21(320, 180),
      rotationDegrees: 90,
      baseDir: tmp,
      sessionId: 'r',
      step: 'pump',
    );
    final d = img.decodeJpg(file.readAsBytesSync())!;
    final top = d.getPixel(90, 40).r;
    final bottom = d.getPixel(90, 280).r;
    expect(top, lessThan(100));
    expect(bottom, greaterThan(150));
  });

  test('BGRA frames keep their colours', () async {
    final file = await encoder.encode(
      bgra(64, 64),
      rotationDegrees: 0,
      baseDir: tmp,
      sessionId: 'b',
      step: 'pump',
    );
    final p = img.decodeJpg(file.readAsBytesSync())!.getPixel(32, 32);
    expect(p.r, greaterThan(220));
    expect(p.g, lessThan(40));
    expect(p.b, lessThan(40));
  });

  test('the path is <base>/fuel_evidence/<session>_<step>_<ms>.jpg', () async {
    final file = await encoder.encode(
      nv21(64, 36),
      rotationDegrees: 0,
      baseDir: tmp,
      sessionId: 'sess-9',
      step: 'dashboard-after',
      now: DateTime.fromMillisecondsSinceEpoch(1700000000123),
    );
    expect(
      file.path,
      '${tmp.path}/fuel_evidence/sess-9_dashboard-after_1700000000123.jpg',
    );
  });

  test(
    'a small file: a dashboard crop stays well under the 20 MB limit',
    () async {
      final file = await encoder.encode(
        nv21(1280, 720),
        rotationDegrees: 90,
        baseDir: tmp,
        sessionId: 's',
        step: 'pump',
      );
      expect(file.lengthSync(), lessThan(400 * 1024));
    },
  );
}
