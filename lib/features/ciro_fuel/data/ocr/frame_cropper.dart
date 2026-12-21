import 'dart:typed_data';

import 'ocr_snapshot.dart';
import 'raw_frame.dart';

/// Crops and copies camera frames (R6). Pure: plane bytes and strides in, a
/// new [Uint8List] out, so it can move into an isolate (T111) unchanged.
class FrameCropper {
  const FrameCropper._();

  /// Copies [rect] out of [frame] into a tightly packed new frame. For NV21
  /// the rectangle must be even-aligned (see `GuideBoxMapper`).
  static RawFrame crop(RawFrame frame, IntRect rect) {
    assert(rect.left >= 0 && rect.top >= 0);
    assert(rect.right <= frame.width && rect.bottom <= frame.height);
    switch (frame.format) {
      case FrameFormat.nv21:
        return _cropNv21(frame, rect);
      case FrameFormat.bgra8888:
        return _cropBgra(frame, rect);
    }
  }

  static RawFrame _cropNv21(RawFrame f, IntRect r) {
    assert(
      r.left.isEven && r.top.isEven && r.width.isEven && r.height.isEven,
      'NV21 crops must be even-aligned',
    );
    final w = r.width;
    final h = r.height;
    final out = Uint8List(w * h * 3 ~/ 2);
    final stride = f.bytesPerRow;
    var o = 0;
    for (var row = 0; row < h; row++) {
      final src = (r.top + row) * stride + r.left;
      out.setRange(o, o + w, f.bytes, src);
      o += w;
    }
    final vuStart = stride * f.height;
    for (var row = 0; row < h ~/ 2; row++) {
      final src = vuStart + (r.top ~/ 2 + row) * stride + r.left;
      out.setRange(o, o + w, f.bytes, src);
      o += w;
    }
    return RawFrame(
      bytes: out,
      width: w,
      height: h,
      bytesPerRow: w,
      format: FrameFormat.nv21,
    );
  }

  static RawFrame _cropBgra(RawFrame f, IntRect r) {
    final rowBytes = r.width * 4;
    final out = Uint8List(rowBytes * r.height);
    for (var row = 0; row < r.height; row++) {
      final src = (r.top + row) * f.bytesPerRow + r.left * 4;
      out.setRange(row * rowBytes, (row + 1) * rowBytes, f.bytes, src);
    }
    return RawFrame(
      bytes: out,
      width: r.width,
      height: r.height,
      bytesPerRow: rowBytes,
      format: FrameFormat.bgra8888,
    );
  }

  /// Full-frame copy for the ring of 3 (the plugin reuses its buffers).
  static RawFrame copy(RawFrame f) => RawFrame(
    bytes: Uint8List.fromList(f.bytes),
    width: f.width,
    height: f.height,
    bytesPerRow: f.bytesPerRow,
    format: f.format,
  );

  /// Rotates a BGRA frame clockwise by a multiple of 90°. Used on iOS, where
  /// ML Kit ignores the rotation hint, so the crop is turned upright first.
  /// Since R53 every sideways dashboard crop goes through here, so whole
  /// pixels are moved as 32-bit words when the rows allow it.
  static RawFrame rotateBgra(RawFrame f, int degrees) {
    assert(f.format == FrameFormat.bgra8888);
    final rot = ((degrees % 360) + 360) % 360;
    if (rot == 0) return f;
    final w = f.width;
    final h = f.height;
    final swap = rot == 90 || rot == 270;
    final ow = swap ? h : w;
    final oh = swap ? w : h;
    final out = Uint8List(ow * oh * 4);
    final aligned =
        f.bytes.offsetInBytes % 4 == 0 &&
        f.bytesPerRow % 4 == 0 &&
        f.bytes.lengthInBytes % 4 == 0;
    if (aligned) {
      final src = f.bytes.buffer.asUint32List(
        f.bytes.offsetInBytes,
        f.bytes.lengthInBytes ~/ 4,
      );
      final dst = out.buffer.asUint32List();
      final stride = f.bytesPerRow ~/ 4;
      for (var y = 0; y < h; y++) {
        final row = y * stride;
        switch (rot) {
          case 90: // (x, y) → (h − 1 − y, x)
            var d = h - 1 - y;
            for (var x = 0; x < w; x++, d += ow) {
              dst[d] = src[row + x];
            }
          case 180: // (x, y) → (w − 1 − x, h − 1 − y)
            var d = (h - 1 - y) * ow + w - 1;
            for (var x = 0; x < w; x++, d--) {
              dst[d] = src[row + x];
            }
          default: // 270: (x, y) → (y, w − 1 − x)
            var d = (w - 1) * ow + y;
            for (var x = 0; x < w; x++, d -= ow) {
              dst[d] = src[row + x];
            }
        }
      }
    } else {
      for (var y = 0; y < h; y++) {
        for (var x = 0; x < w; x++) {
          final int nx;
          final int ny;
          switch (rot) {
            case 90:
              nx = h - 1 - y;
              ny = x;
            case 180:
              nx = w - 1 - x;
              ny = h - 1 - y;
            default: // 270
              nx = y;
              ny = w - 1 - x;
          }
          final s = y * f.bytesPerRow + x * 4;
          final d = (ny * ow + nx) * 4;
          out[d] = f.bytes[s];
          out[d + 1] = f.bytes[s + 1];
          out[d + 2] = f.bytes[s + 2];
          out[d + 3] = f.bytes[s + 3];
        }
      }
    }
    return RawFrame(
      bytes: out,
      width: ow,
      height: oh,
      bytesPerRow: ow * 4,
      format: FrameFormat.bgra8888,
    );
  }
}
