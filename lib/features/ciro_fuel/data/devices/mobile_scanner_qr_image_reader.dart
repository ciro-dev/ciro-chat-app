import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' show Offset, Size;

import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import 'package:injectable/injectable.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/value_mark.dart';
import '../../domain/services/qr_image_reader.dart';

/// Finds the car QR code in the evidence JPEG with `mobile_scanner` (R4), so
/// the app has one barcode path. The controller lives only for the call. The
/// code's corners become its mark on the photo (R39).
@Injectable(as: QrImageReader)
class MobileScannerQrImageReader implements QrImageReader {
  /// Test seam: runs the analysis on [path].
  @visibleForTesting
  Future<BarcodeCapture?> Function(String path)? analyze;

  /// Test seam: the picture's size when the capture doesn't give one.
  @visibleForTesting
  Future<Size?> Function(String path)? imageSizeOf;

  @override
  Future<QrRead?> readQr(String imagePath) async {
    final run = analyze;
    BarcodeCapture? capture;
    if (run != null) {
      capture = await run(imagePath);
    } else {
      final controller = MobileScannerController(
        autoStart: false,
        formats: const [BarcodeFormat.qrCode],
      );
      try {
        capture = await controller.analyzeImage(
          imagePath,
          formats: const [BarcodeFormat.qrCode],
        );
      } finally {
        await controller.dispose();
      }
    }
    if (capture == null) return null;
    for (final b in capture.barcodes) {
      final v = b.rawValue;
      if (v == null || v.isEmpty) continue;
      return QrRead(v, box: await _markOf(b.corners, capture.size, imagePath));
    }
    return null;
  }

  Future<ValueMark?> _markOf(
    List<Offset> corners,
    Size captureSize,
    String imagePath,
  ) async {
    if (corners.length < 2) return null;
    var size = captureSize;
    if (size.isEmpty) {
      try {
        size = await (imageSizeOf ?? _jpegSize)(imagePath) ?? Size.zero;
      } catch (e) {
        debugPrint('[QrImageReader] picture size: $e');
        return null;
      }
    }
    if (size.isEmpty) return null;
    var minX = double.infinity, minY = double.infinity;
    var maxX = -double.infinity, maxY = -double.infinity;
    for (final c in corners) {
      minX = math.min(minX, c.dx);
      minY = math.min(minY, c.dy);
      maxX = math.max(maxX, c.dx);
      maxY = math.max(maxY, c.dy);
    }
    return ValueMark.fromFractions(
      MarkedValue.ciroCode,
      left: minX / size.width,
      top: minY / size.height,
      width: (maxX - minX) / size.width,
      height: (maxY - minY) / size.height,
    );
  }

  /// The evidence JPEG's size from its header, without decoding the pixels.
  static Future<Size?> _jpegSize(String path) async {
    final info = img.JpegDecoder().startDecode(await File(path).readAsBytes());
    if (info == null) return null;
    return Size(info.width.toDouble(), info.height.toDouble());
  }
}
