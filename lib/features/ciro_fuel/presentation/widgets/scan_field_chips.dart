import 'dart:ui' show ImageFilter;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../domain/entities/fuel_enums.dart';
import 'fuel_assets.dart';
import 'fuel_style.dart';

String scanFieldLabel(ScanField f) => switch (f) {
  ScanField.odometer => 'fuel.capture.field_odometer'.tr(),
  ScanField.dte => 'fuel.capture.field_dte'.tr(),
  ScanField.fuelGauge => 'fuel.capture.field_fuel_gauge'.tr(),
  ScanField.liters => 'fuel.capture.field_liters'.tr(),
  ScanField.unitPrice => 'fuel.capture.field_unit_price'.tr(),
  ScanField.total => 'fuel.capture.field_total'.tr(),
};

/// One chip per value the phone reads (FR-023, PU-021), in the prototype's
/// dark pills: not found, a reading spinner, or green with a check once
/// locked. The fuel gauge has a chip on step 1 only when the phone reads it
/// (FR-048); like the range, it never holds the lock back.
class ScanFieldChips extends StatelessWidget {
  const ScanFieldChips({
    super.key,
    required this.fields,
    required this.states,
    this.ciroCodeRead,
  });

  /// In the order shown, after the Ciro code chip.
  final List<ScanField> fields;
  final Map<ScanField, ScanFieldState> states;

  /// Step 1 only: `null` hides the Ciro code chip, `false` shows it not yet
  /// read, `true` read. It never blocks the lock.
  final bool? ciroCodeRead;

  @override
  Widget build(BuildContext context) {
    final ciro = ciroCodeRead;
    return Wrap(
      alignment: WrapAlignment.center,
      spacing: 8,
      runSpacing: 8,
      children: [
        if (ciro != null)
          ScanFieldChip(
            key: const ValueKey('chip-ciro-code'),
            label: 'fuel.capture.field_ciro_code'.tr(),
            state: ciro ? ScanFieldState.locked : ScanFieldState.notFound,
          ),
        for (final f in fields)
          ScanFieldChip(
            key: ValueKey('chip-${f.name}'),
            label: scanFieldLabel(f),
            state: states[f] ?? ScanFieldState.notFound,
          ),
      ],
    );
  }
}

class ScanFieldChip extends StatelessWidget {
  const ScanFieldChip({super.key, required this.label, required this.state});

  final String label;
  final ScanFieldState state;

  @override
  Widget build(BuildContext context) {
    final locked = state == ScanFieldState.locked;
    final Widget icon = switch (state) {
      ScanFieldState.locked => const Icon(
        Icons.check_rounded,
        key: ValueKey('locked'),
        size: 15,
        color: Colors.white,
      ),
      ScanFieldState.reading => const SizedBox(
        key: ValueKey('reading'),
        width: 13,
        height: 13,
        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
      ),
      ScanFieldState.notFound => Icon(
        Icons.radio_button_unchecked,
        key: const ValueKey('notFound'),
        size: 14,
        color: Colors.white.withValues(alpha: 0.75),
      ),
    };
    return Semantics(
      label: label,
      value: switch (state) {
        ScanFieldState.locked => 'fuel.capture.field_locked'.tr(),
        ScanFieldState.reading => 'fuel.capture.field_reading'.tr(),
        ScanFieldState.notFound => 'fuel.capture.field_not_found'.tr(),
      },
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: locked ? FuelColors.detect : FuelColors.cameraChip,
          borderRadius: BorderRadius.circular(FuelRadius.pill),
          border: locked
              ? null
              : Border.all(color: FuelColors.cameraChipBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            icon,
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: FuelText.chip.copyWith(
                  fontWeight: locked ? FontWeight.w700 : FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// An instruction pill on the camera, as the prototype's
/// `camera_instruction_pill.dart`: black 45 % with a white 12 % border,
/// frosted when [kFuelFrostedCamera] is on. [leading] defaults to the QR icon;
/// [CameraHintPill.plain] has none.
class CameraHintPill extends StatelessWidget {
  const CameraHintPill(this.text, {super.key, this.leading}) : _icon = true;

  const CameraHintPill.plain(this.text, {super.key})
    : leading = null,
      _icon = false;

  final String text;
  final Widget? leading;
  final bool _icon;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(FuelRadius.pill);
    Widget pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
      decoration: BoxDecoration(
        color: FuelColors.cameraPill,
        borderRadius: radius,
        border: Border.all(color: FuelColors.cameraPillBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_icon) ...[
            leading ?? SvgPicture.asset(FuelAssets.qr, width: 18, height: 18),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Text(
              text,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: FuelFont.family,
                color: Colors.white,
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
    if (kFuelFrostedCamera) {
      pill = ClipRRect(
        borderRadius: radius,
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
          child: pill,
        ),
      );
    }
    return pill;
  }
}
