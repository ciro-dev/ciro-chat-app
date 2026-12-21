import 'dart:ui' show Offset, Size;

import 'package:ciro_chat_app/features/ciro_fuel/data/devices/mobile_scanner_qr_image_reader.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

void main() {
  test('returns the first non-empty QR value', () async {
    final reader = MobileScannerQrImageReader()
      ..analyze = (_) async => const BarcodeCapture(
        barcodes: [
          Barcode(rawValue: ''),
          Barcode(rawValue: 'ciro-fuel:car:ABC123'),
        ],
      );
    expect((await reader.readQr('/tmp/x.jpg'))?.value, 'ciro-fuel:car:ABC123');
  });

  test('returns null when there is no QR code', () async {
    final reader = MobileScannerQrImageReader()..analyze = (_) async => null;
    expect(await reader.readQr('/tmp/x.jpg'), isNull);
    reader.analyze = (_) async => const BarcodeCapture(barcodes: []);
    expect(await reader.readQr('/tmp/x.jpg'), isNull);
  });

  const corners = [
    Offset(100, 200),
    Offset(300, 210),
    Offset(290, 400),
    Offset(110, 390),
  ];

  test(
    'the barcode corners become a Ciro code mark on the photo (R39)',
    () async {
      final reader = MobileScannerQrImageReader()
        ..analyze = (_) async => const BarcodeCapture(
          size: Size(1000, 2000),
          barcodes: [Barcode(rawValue: 'ciro-fuel:car:AB12', corners: corners)],
        );
      final read = (await reader.readQr('/tmp/x.jpg'))!;
      final box = read.box!;
      expect(box.value, MarkedValue.ciroCode);
      expect(box.left, closeTo(0.1, 1e-9));
      expect(box.top, closeTo(0.1, 1e-9));
      expect(box.width, closeTo(0.2, 1e-9));
      expect(box.height, closeTo(0.1, 1e-9));
    },
  );

  test('no capture size: the photo size comes from the file', () async {
    final reader = MobileScannerQrImageReader()
      ..analyze = ((_) async => const BarcodeCapture(
        barcodes: [Barcode(rawValue: 'AB12', corners: corners)],
      ))
      ..imageSizeOf = (_) async => const Size(1000, 2000);
    expect((await reader.readQr('/tmp/x.jpg'))!.box!.left, closeTo(0.1, 1e-9));
  });

  test('no corners or no size: the value without a mark', () async {
    final reader = MobileScannerQrImageReader()
      ..analyze = ((_) async =>
          const BarcodeCapture(barcodes: [Barcode(rawValue: 'AB12')]))
      ..imageSizeOf = (_) async => null;
    final read = (await reader.readQr('/tmp/x.jpg'))!;
    expect(read.value, 'AB12');
    expect(read.box, isNull);
  });
}
