import 'package:equatable/equatable.dart';

import 'fuel_enums.dart';

/// Where a read value sits on the evidence photo (PU-032, research R39): a
/// rectangle as fractions of the photo, each in 0–1.
class ValueMark extends Equatable {
  const ValueMark._(this.value, this.left, this.top, this.width, this.height);

  /// `null` for a box that is empty or leaves the photo: it is dropped, not
  /// clamped, so a label never points at the wrong place.
  static ValueMark? fromFractions(
    MarkedValue value, {
    required double left,
    required double top,
    required double width,
    required double height,
  }) {
    const slack = 1e-9;
    final ok =
        left.isFinite &&
        top.isFinite &&
        width.isFinite &&
        height.isFinite &&
        left >= -slack &&
        top >= -slack &&
        width > 0 &&
        height > 0 &&
        left + width <= 1 + slack &&
        top + height <= 1 + slack;
    return ok ? ValueMark._(value, left, top, width, height) : null;
  }

  final MarkedValue value;
  final double left;
  final double top;
  final double width;
  final double height;

  @override
  List<Object?> get props => [value, left, top, width, height];
}
