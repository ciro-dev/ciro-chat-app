import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../../core/routing/app_router.dart';
import '../../domain/rules/ciro_id.dart';

/// Scans another user's QR code and opens their profile in its place. Any
/// other code shows a message and scanning goes on.
class CiroIdScanPage extends StatefulWidget {
  const CiroIdScanPage({super.key, this.scannerBuilder});

  /// Replaces the camera in tests.
  final Widget Function(void Function(String raw) onDetect)? scannerBuilder;

  @override
  State<CiroIdScanPage> createState() => _CiroIdScanPageState();
}

class _CiroIdScanPageState extends State<CiroIdScanPage> {
  MobileScannerController? _controller;
  bool _invalid = false;
  bool _done = false;

  @override
  void initState() {
    super.initState();
    if (widget.scannerBuilder == null) {
      _controller = MobileScannerController(
        formats: const [BarcodeFormat.qrCode],
        detectionSpeed: DetectionSpeed.noDuplicates,
      );
    }
  }

  @override
  void dispose() {
    _controller?.dispose();
    super.dispose();
  }

  void _onDetect(String raw) {
    if (_done || !mounted) return;
    final link = parseProfileLink(raw);
    if (link == null) {
      if (!_invalid) setState(() => _invalid = true);
      return;
    }
    _done = true;
    context.pushReplacement(
      AppRouterName.profileLinkPath(link.ciroId, link.code),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        title: Text(
          'profile_qr_scan_title'.tr(),
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            color: Colors.black,
            fontSize: 17,
          ),
        ),
        iconTheme: const IconThemeData(color: Colors.black),
        leading: IconButton(
          icon: const Icon(Icons.close),
          onPressed: () => context.pop(),
        ),
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          widget.scannerBuilder?.call(_onDetect) ??
              MobileScanner(
                controller: _controller,
                onDetect: (capture) {
                  for (final barcode in capture.barcodes) {
                    final raw = barcode.rawValue;
                    if (raw != null) _onDetect(raw);
                  }
                },
                errorBuilder: (_, _) => Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'profile_qr_camera_denied'.tr(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.white),
                    ),
                  ),
                ),
              ),
          SafeArea(
            child: Align(
              alignment: Alignment.bottomCenter,
              child: Container(
                margin: const EdgeInsets.all(18),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Text(
                  _invalid
                      ? 'profile_qr_not_ciro'.tr()
                      : 'profile_qr_scan_hint'.tr(),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: _invalid ? const Color(0xFFFFB4AB) : Colors.white,
                    fontSize: 15,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
