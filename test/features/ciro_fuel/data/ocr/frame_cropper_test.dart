import 'dart:typed_data';

import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/frame_cropper.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/input_image_factory.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/ocr_snapshot.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/raw_frame.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// 8×6 NV21: Y(x, y) = y * 10 + x, VU pair (i, j) = (100 + j * 4 + i, 200 + ...).
RawFrame nv21Frame({int stride = 8}) {
  const w = 8, h = 6;
  final bytes = Uint8List(stride * h * 3 ~/ 2);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      bytes[y * stride + x] = y * 10 + x;
    }
  }
  final vuStart = stride * h;
  for (var j = 0; j < h ~/ 2; j++) {
    for (var i = 0; i < w ~/ 2; i++) {
      bytes[vuStart + j * stride + i * 2] = 100 + j * 4 + i; // V
      bytes[vuStart + j * stride + i * 2 + 1] = 200 + j * 4 + i; // U
    }
  }
  return RawFrame(
    bytes: bytes,
    width: w,
    height: h,
    bytesPerRow: stride,
    format: FrameFormat.nv21,
  );
}

void main() {
  group('NV21 crop', () {
    test('copies the Y rows and then the VU rows at half resolution', () {
      final out = FrameCropper.crop(
        nv21Frame(),
        const IntRect(2, 2, 6, 6), // 4×4 at (2,2)
      );
      expect(out.width, 4);
      expect(out.height, 4);
      expect(out.bytesPerRow, 4);
      expect(out.bytes.length, 4 * 4 * 3 ~/ 2);
      // Y rows 2..5, columns 2..5.
      expect(out.bytes.sublist(0, 4), [22, 23, 24, 25]);
      expect(out.bytes.sublist(12, 16), [52, 53, 54, 55]);
      // VU rows 1..2 (top / 2 = 1), pairs 1..2 (left / 2 = 1).
      expect(out.bytes.sublist(16, 20), [105, 205, 106, 206]);
      expect(out.bytes.sublist(20, 24), [109, 209, 110, 210]);
    });

    test('respects a Y/VU stride larger than the width', () {
      final tight = FrameCropper.crop(nv21Frame(), const IntRect(2, 2, 6, 6));
      final padded = FrameCropper.crop(
        nv21Frame(stride: 12),
        const IntRect(2, 2, 6, 6),
      );
      expect(padded.bytes, tight.bytes);
    });

    test('a whole-frame crop equals the input', () {
      final f = nv21Frame();
      final out = FrameCropper.crop(f, const IntRect(0, 0, 8, 6));
      expect(out.bytes, f.bytes);
    });
  });

  group('BGRA crop', () {
    RawFrame bgra({required int stride}) {
      const w = 4, h = 3;
      final b = Uint8List(stride * h);
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final o = y * stride + x * 4;
          b[o] = x;
          b[o + 1] = y;
          b[o + 2] = 7;
          b[o + 3] = 255;
        }
      }
      return RawFrame(
        bytes: b,
        width: w,
        height: h,
        bytesPerRow: stride,
        format: FrameFormat.bgra8888,
      );
    }

    test('respects bytesPerRow padding', () {
      final out = FrameCropper.crop(
        bgra(stride: 24),
        const IntRect(1, 1, 3, 3),
      );
      expect(out.bytesPerRow, 8);
      expect(out.width, 2);
      expect(out.height, 2);
      expect(out.bytes.length, 16);
      expect(out.bytes.sublist(0, 4), [1, 1, 7, 255]);
      expect(out.bytes.sublist(4, 8), [2, 1, 7, 255]);
      expect(out.bytes.sublist(8, 12), [1, 2, 7, 255]);
    });

    test('padding makes no difference to the result', () {
      expect(
        FrameCropper.crop(bgra(stride: 16), const IntRect(1, 0, 4, 2)).bytes,
        FrameCropper.crop(bgra(stride: 40), const IntRect(1, 0, 4, 2)).bytes,
      );
    });

    test('rotateBgra turns the frame clockwise', () {
      // 2×1: pixel A then B. After 90° CW it is 1×2: A on top of B.
      final f = RawFrame(
        bytes: Uint8List.fromList([1, 1, 1, 255, 2, 2, 2, 255]),
        width: 2,
        height: 1,
        bytesPerRow: 8,
        format: FrameFormat.bgra8888,
      );
      final r90 = FrameCropper.rotateBgra(f, 90);
      expect((r90.width, r90.height), (1, 2));
      expect(r90.bytes, [1, 1, 1, 255, 2, 2, 2, 255]);
      final r180 = FrameCropper.rotateBgra(f, 180);
      expect(r180.bytes, [2, 2, 2, 255, 1, 1, 1, 255]);
      final r270 = FrameCropper.rotateBgra(f, 270);
      expect((r270.width, r270.height), (1, 2));
      expect(r270.bytes, [2, 2, 2, 255, 1, 1, 1, 255]);
      expect(identical(FrameCropper.rotateBgra(f, 0), f), isTrue);
    });

    test('rotateBgra moves the same pixels whether or not the rows are '
        'word-aligned, and leaves row padding behind (R53)', () {
      // 3×2 pixels, each one numbered in all four bytes, with 4 bytes of
      // padding at the end of each row.
      const w = 3;
      const h = 2;
      const stride = w * 4 + 4;
      Uint8List pixels() {
        final b = Uint8List(stride * h);
        for (var y = 0; y < h; y++) {
          for (var x = 0; x < w; x++) {
            b.fillRange(y * stride + x * 4, y * stride + x * 4 + 4, y * w + x);
          }
          b.fillRange(y * stride + w * 4, (y + 1) * stride, 99);
        }
        return b;
      }

      RawFrame frame(Uint8List bytes) => RawFrame(
        bytes: bytes,
        width: w,
        height: h,
        bytesPerRow: stride,
        format: FrameFormat.bgra8888,
      );

      // The same bytes one byte into a larger buffer: not word-aligned.
      final shifted = Uint8List(stride * h + 1)
        ..setRange(1, stride * h + 1, pixels());
      final unaligned = Uint8List.sublistView(shifted, 1);
      // Pixel numbers, row by row, after each turn: 0 1 2 / 3 4 5 turned.
      const want = {
        90: [3, 0, 4, 1, 5, 2],
        180: [5, 4, 3, 2, 1, 0],
        270: [2, 5, 1, 4, 0, 3],
      };
      for (final MapEntry(key: rot, value: order) in want.entries) {
        for (final bytes in [pixels(), unaligned]) {
          final r = FrameCropper.rotateBgra(frame(bytes), rot);
          expect(r.bytesPerRow, r.width * 4);
          expect(
            [for (var i = 0; i < r.bytes.length; i += 4) r.bytes[i]],
            order,
            reason: '$rot°, offset ${bytes.offsetInBytes}',
          );
        }
      }
    });
  });

  test('copy equals the input and does not alias it', () {
    final f = nv21Frame();
    final c = FrameCropper.copy(f);
    expect(c.bytes, f.bytes);
    expect(identical(c.bytes, f.bytes), isFalse);
    f.bytes[0] = 99;
    expect(c.bytes[0], isNot(99));
  });

  test('yuv420ToNv21 interleaves V then U and drops row padding', () {
    final y = Uint8List.fromList([
      1, 2, 99, //
      3, 4, 99,
    ]);
    final u = Uint8List.fromList([50, 0]);
    final v = Uint8List.fromList([60, 0]);
    final f = RawFrame.yuv420ToNv21(
      width: 2,
      height: 2,
      y: y,
      yRowStride: 3,
      u: u,
      v: v,
      uvRowStride: 2,
      uvPixelStride: 1,
    );
    expect(f.bytes, [1, 2, 3, 4, 60, 50]);
    expect(f.bytesPerRow, 2);
  });

  group('InputImageFactory', () {
    test('NV21 metadata', () {
      final crop = FrameCropper.crop(nv21Frame(), const IntRect(2, 2, 6, 6));
      final image = InputImageFactory.fromCrop(crop, rotationDegrees: 90);
      final m = image.metadata!;
      expect(m.size.width, 4);
      expect(m.size.height, 4);
      expect(m.rotation, InputImageRotation.rotation90deg);
      expect(m.format, InputImageFormat.nv21);
      expect(m.bytesPerRow, 4);
      expect(image.bytes, crop.bytes);
    });

    test('BGRA metadata and rotation normalisation', () {
      final crop = RawFrame(
        bytes: Uint8List(16),
        width: 2,
        height: 2,
        bytesPerRow: 8,
        format: FrameFormat.bgra8888,
      );
      final m = InputImageFactory.fromCrop(
        crop,
        rotationDegrees: -90,
      ).metadata!;
      expect(m.format, InputImageFormat.bgra8888);
      expect(m.rotation, InputImageRotation.rotation270deg);
      expect(m.bytesPerRow, 8);
    });
  });
}
