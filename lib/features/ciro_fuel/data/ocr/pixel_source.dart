import 'dart:typed_data';

import 'raw_frame.dart';

/// Colour pixels in the upright crop's own coordinates: the same coordinates
/// as the recognised text's boxes (R48).
abstract interface class PixelSource {
  int get width;
  int get height;

  /// `0xRRGGBB` at ([x], [y]); both in range.
  int rgbAt(int x, int y);
}

/// A guide box crop as it came from the camera, seen upright. The crop is in
/// the buffer's orientation; [rotationDegrees] is the clockwise turn that
/// makes it upright (the one the recognizer applied), 0 when the crop was
/// already turned.
class UprightCrop implements PixelSource {
  UprightCrop(this.frame, int rotationDegrees)
    : _rot = ((rotationDegrees % 360) + 360) % 360;

  final RawFrame frame;
  final int _rot;

  bool get _swap => _rot == 90 || _rot == 270;

  @override
  int get width => _swap ? frame.height : frame.width;

  @override
  int get height => _swap ? frame.width : frame.height;

  @override
  int rgbAt(int x, int y) {
    // Upright (x, y) back to the buffer: the inverse of a clockwise turn.
    final w = frame.width;
    final h = frame.height;
    final (int bx, int by) = switch (_rot) {
      90 => (y, h - 1 - x),
      180 => (w - 1 - x, h - 1 - y),
      270 => (w - 1 - y, x),
      _ => (x, y),
    };
    return _bufferRgb(bx, by);
  }

  int _bufferRgb(int x, int y) {
    final f = frame;
    final b = f.bytes;
    switch (f.format) {
      case FrameFormat.bgra8888:
        final i = y * f.bytesPerRow + x * 4;
        return (b[i + 2] << 16) | (b[i + 1] << 8) | b[i];
      case FrameFormat.nv21:
        // Same conversion as the evidence photo (evidence_encoder.dart).
        final yy = b[y * f.bytesPerRow + x];
        final vu =
            f.bytesPerRow * f.height + (y >> 1) * f.bytesPerRow + (x & ~1);
        final v = b[vu] - 128;
        final u = b[vu + 1] - 128;
        final r = _clamp(yy + 1.402 * v);
        final g = _clamp(yy - 0.344136 * u - 0.714136 * v);
        final bl = _clamp(yy + 1.772 * u);
        return (r << 16) | (g << 8) | bl;
    }
  }

  static int _clamp(double v) => v < 0 ? 0 : (v > 255 ? 255 : v.round());
}

/// Plain `0xRRGGBB` pixels, row by row. For tests and synthetic frames.
class RgbImage implements PixelSource {
  RgbImage(this.width, this.height, [Uint32List? pixels])
    : pixels = pixels ?? Uint32List(width * height),
      assert(pixels == null || pixels.length == width * height);

  @override
  final int width;
  @override
  final int height;
  final Uint32List pixels;

  @override
  int rgbAt(int x, int y) => pixels[y * width + x];

  void set(int x, int y, int rgb) {
    if (x < 0 || y < 0 || x >= width || y >= height) return;
    pixels[y * width + x] = rgb;
  }

  void fill(int rgb) => pixels.fillRange(0, pixels.length, rgb);
}
