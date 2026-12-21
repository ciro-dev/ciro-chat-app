import 'package:equatable/equatable.dart';

import 'fuel_enums.dart';
import 'readings.dart';
import 'value_mark.dart';

/// One update from a reader: the field chips, and the lock when it happens.
class ScanProgress<R> extends Equatable {
  const ScanProgress({
    required this.fields,
    this.locked,
    this.evidence,
    this.marks = const [],
    this.textTooSmall = false,
  });

  final Map<ScanField, ScanFieldState> fields;

  /// While scanning: even the tallest number in the box is too small to read
  /// well, so the driver should move closer (R51).
  final bool textTooSmall;

  /// Non-null once locked.
  final R? locked;

  /// With [locked].
  final EvidencePhoto? evidence;

  /// With [locked]: where each value was read on the evidence photo (R39).
  final List<ValueMark> marks;

  bool get isLocked => locked != null;

  @override
  List<Object?> get props => [fields, locked, evidence, marks, textTooSmall];
}
