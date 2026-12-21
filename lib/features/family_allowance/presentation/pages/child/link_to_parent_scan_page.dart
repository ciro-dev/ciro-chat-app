import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../../../../../core/theme/app_colors.dart';
import '../../bloc/link_to_parent_cubit.dart';
import 'link_confirm_page.dart';

/// Child: scan the parent's QR code (`cirochat://family/link?c=…`). Once a
/// code is read the scanner stops and [LinkConfirmPage] takes over.
class LinkToParentScanPage extends StatefulWidget {
  const LinkToParentScanPage({super.key});

  @override
  State<LinkToParentScanPage> createState() => _LinkToParentScanPageState();
}

class _LinkToParentScanPageState extends State<LinkToParentScanPage>
    with WidgetsBindingObserver {
  final MobileScannerController _controller = MobileScannerController(
    formats: const [BarcodeFormat.qrCode],
    detectionSpeed: DetectionSpeed.noDuplicates,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      context.read<LinkToParentCubit>().onResumed();
    }
  }

  void _onDetect(BarcodeCapture capture) {
    final cubit = context.read<LinkToParentCubit>();
    if (cubit.state.status != LinkToParentStatus.scanning) return;
    for (final barcode in capture.barcodes) {
      final raw = barcode.rawValue;
      if (raw != null && raw.isNotEmpty) {
        cubit.onScanned(raw);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<LinkToParentCubit, LinkToParentState>(
      listenWhen: (a, b) =>
          (a.status == LinkToParentStatus.scanning) !=
          (b.status == LinkToParentStatus.scanning),
      listener: (context, state) {
        if (state.status == LinkToParentStatus.scanning) {
          _controller.start();
        } else {
          _controller.stop();
        }
      },
      builder: (context, state) {
        final scanning = state.status == LinkToParentStatus.scanning;
        return Scaffold(
          backgroundColor: scanning ? Colors.black : AppColors.background,
          extendBodyBehindAppBar: scanning,
          appBar: AppBar(
            backgroundColor: scanning ? Colors.transparent : null,
            foregroundColor: scanning ? Colors.white : null,
            elevation: 0,
            leading: IconButton(
              icon: const Icon(Icons.close),
              onPressed: () => context.pop(),
            ),
            title: Text('allowance.link.title'.tr()),
          ),
          body: scanning
              ? Stack(
                  children: [
                    MobileScanner(
                      controller: _controller,
                      onDetect: _onDetect,
                      errorBuilder: (context, error) => Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            'allowance.link.cameraDenied'.tr(),
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: Colors.white),
                          ),
                        ),
                      ),
                    ),
                    Center(
                      child: Container(
                        width: 250,
                        height: 250,
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: AppColors.primary,
                            width: 3,
                          ),
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                    ),
                    PositionedDirectional(
                      bottom: 60,
                      start: 24,
                      end: 24,
                      child: Text(
                        'allowance.link.scanHint'.tr(),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                        ),
                      ),
                    ),
                  ],
                )
              : const SafeArea(child: LinkConfirmPage()),
        );
      },
    );
  }
}
