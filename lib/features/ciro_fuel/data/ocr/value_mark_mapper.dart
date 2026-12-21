import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/value_mark.dart';
import 'ocr_snapshot.dart';

/// Turns a box in the upright crop's pixels into a mark on the evidence photo
/// (research R39). The photo is the whole frame turned upright by the same
/// clockwise rotation as the crop, so the upright crop sits inside it at one
/// offset: the crop rectangle turned with the frame. Runs once per lock.
class ValueMarkMapper {
  const ValueMarkMapper._();

  /// [crop] is the guide box crop in the raw buffer ([bufferWidth] ×
  /// [bufferHeight], before rotation). `null` when the box leaves the photo.
  static ValueMark? toPhoto(
    MarkedValue value,
    IntRect box, {
    required IntRect crop,
    required int bufferWidth,
    required int bufferHeight,
    required int rotationDegrees,
  }) {
    final rot = ((rotationDegrees % 360) + 360) % 360;
    final swap = rot == 90 || rot == 270;
    final photoW = swap ? bufferHeight : bufferWidth;
    final photoH = swap ? bufferWidth : bufferHeight;
    if (photoW <= 0 || photoH <= 0) return null;
    // Where the upright crop's top-left lands in the upright frame.
    final (int x, int y) = switch (rot) {
      90 => (bufferHeight - crop.bottom, crop.left),
      180 => (bufferWidth - crop.right, bufferHeight - crop.bottom),
      270 => (crop.top, bufferWidth - crop.right),
      _ => (crop.left, crop.top),
    };
    return ValueMark.fromFractions(
      value,
      left: (x + box.left) / photoW,
      top: (y + box.top) / photoH,
      width: box.width / photoW,
      height: box.height / photoH,
    );
  }
}
