import 'package:equatable/equatable.dart';

import '../entities/value_mark.dart';

/// A QR code found in a picture: its text, and where it sits on the picture
/// when the reader can tell (R39).
class QrRead extends Equatable {
  const QrRead(this.value, {this.box});

  final String value;
  final ValueMark? box;

  @override
  List<Object?> get props => [value, box];

  /// Never prints [value]: on a car it is the tag id (G-38).
  @override
  String toString() => 'QrRead(box: ${box != null})';
}

/// Finds a QR code in a picture (R4). `null` when there is none.
abstract interface class QrImageReader {
  Future<QrRead?> readQr(String imagePath);
}
