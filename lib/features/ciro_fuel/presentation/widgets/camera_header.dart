import 'dart:ui' show ImageFilter;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'fuel_assets.dart';
import 'fuel_style.dart';

/// The prototype's camera header (design/screens.md §9): Close at the start
/// side, the title and step label in the middle, the flash at the end side,
/// as round glass buttons on the dark camera view.
class CameraHeader extends StatelessWidget {
  const CameraHeader({
    super.key,
    required this.title,
    this.stepLabel,
    this.torchOn = false,
    this.onTorch,
    this.onClose,
  });

  final String title;
  final String? stepLabel;
  final bool torchOn;

  /// `null` hides the torch (only offered while scanning).
  final VoidCallback? onTorch;
  final VoidCallback? onClose;

  static const _shadow = [Shadow(color: Colors.black45, blurRadius: 8)];

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 8, 18, 8),
      child: Row(
        children: [
          CameraGlassButton(
            key: const ValueKey('camera-close'),
            tooltip: 'fuel.common.close'.tr(),
            onTap: onClose,
            child: SvgPicture.asset(FuelAssets.close, width: 20, height: 20),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  textAlign: TextAlign.center,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: FuelFont.family,
                    color: Colors.white,
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    shadows: _shadow,
                  ),
                ),
                if (stepLabel != null) ...[
                  const SizedBox(height: 3),
                  Text(
                    stepLabel!,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: FuelFont.family,
                      color: Colors.white.withValues(alpha: 0.8),
                      fontSize: 12.5,
                      fontWeight: FontWeight.w500,
                      shadows: _shadow,
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(width: 10),
          onTorch == null
              ? const SizedBox(
                  width: FuelSizes.cameraButton,
                  height: FuelSizes.cameraButton,
                )
              : CameraGlassButton(
                  key: const ValueKey('torch'),
                  tooltip: torchOn
                      ? 'fuel.capture.torch_on'.tr()
                      : 'fuel.capture.torch_off'.tr(),
                  onTap: onTorch,
                  child: SvgPicture.asset(
                    torchOn ? FuelAssets.flashOn : FuelAssets.flashOff,
                    width: 20,
                    height: 20,
                  ),
                ),
        ],
      ),
    );
  }
}

/// The prototype's round glass button on the camera: white 18 % with a white
/// 22 % border, frosted when [kFuelFrostedCamera] is on (research R36).
class CameraGlassButton extends StatelessWidget {
  const CameraGlassButton({
    super.key,
    required this.child,
    required this.tooltip,
    this.onTap,
    this.size = FuelSizes.cameraButton,
  });

  final Widget child;
  final String tooltip;
  final VoidCallback? onTap;
  final double size;

  @override
  Widget build(BuildContext context) {
    Widget button = Material(
      color: FuelColors.cameraButton,
      shape: const CircleBorder(
        side: BorderSide(color: FuelColors.cameraButtonBorder),
      ),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Center(child: child),
        ),
      ),
    );
    if (kFuelFrostedCamera) {
      button = ClipOval(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
          child: button,
        ),
      );
    }
    return Tooltip(message: tooltip, child: button);
  }
}
