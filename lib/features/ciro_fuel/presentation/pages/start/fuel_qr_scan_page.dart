import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../domain/rules/car_qr_payload.dart';
import '../../widgets/flow_header.dart';
import '../../widgets/fuel_style.dart';

/// Builds the live scanner. Tests replace it with a fake (no camera).
typedef QrScannerBuilder =
    Widget Function(BuildContext context, void Function(String raw) onDetect);

Widget _mobileScanner(
  BuildContext context,
  void Function(String raw) onDetect,
) {
  return MobileScanner(
    controller: MobileScannerController(
      formats: const [BarcodeFormat.qrCode],
      detectionSpeed: DetectionSpeed.noDuplicates,
    ),
    onDetect: (capture) {
      for (final b in capture.barcodes) {
        final raw = b.rawValue;
        if (raw != null) onDetect(raw);
      }
    },
    errorBuilder: (context, error) => Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          'fuel.start.qr_camera_denied'.tr(),
          textAlign: TextAlign.center,
          style: const TextStyle(color: Colors.white),
        ),
      ),
    ),
  );
}

/// Scans the car QR code (FR-015). It stops on the first valid payload and
/// pops with it; an invalid one shows a message and scanning goes on. There is
/// no text input.
class FuelQrScanPage extends StatefulWidget {
  const FuelQrScanPage({super.key, this.scannerBuilder = _mobileScanner});

  final QrScannerBuilder scannerBuilder;

  @override
  State<FuelQrScanPage> createState() => _FuelQrScanPageState();
}

class _FuelQrScanPageState extends State<FuelQrScanPage> {
  bool _invalid = false;
  bool _done = false;

  void _onDetect(String raw) {
    if (_done) return;
    if (parseCarQrPayload(raw) == null) {
      if (!_invalid) setState(() => _invalid = true);
      return;
    }
    _done = true;
    context.pop(raw);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        fit: StackFit.expand,
        children: [
          widget.scannerBuilder(context, _onDetect),
          SafeArea(
            child: Column(
              children: [
                Container(
                  color: Colors.white,
                  child: FlowHeader(
                    title: 'fuel.start.qr_title'.tr(),
                    onClose: () => context.pop(),
                  ),
                ),
                const Spacer(),
                Container(
                  margin: const EdgeInsets.all(18),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.black54,
                    borderRadius: BorderRadius.circular(FuelRadius.iconBox),
                  ),
                  child: Text(
                    _invalid
                        ? 'fuel.start.qr_not_ciro'.tr()
                        : 'fuel.start.qr_hint'.tr(),
                    key: const ValueKey('qr-message'),
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: _invalid ? const Color(0xFFFFB4AB) : Colors.white,
                      fontSize: 15,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
