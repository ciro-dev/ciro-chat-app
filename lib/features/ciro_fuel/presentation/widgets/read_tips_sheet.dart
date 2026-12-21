import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../domain/entities/fuel_enums.dart';
import 'fuel_style.dart';
import 'sideways_layout.dart';

/// Which step is asking for tips: the pump never offers a skip.
enum TipsStep { dashboard, pump }

/// Shown when a read times out (FR-026). One attempt: tips and Rescan. Three
/// or more: "Can't read", and on dashboard steps the owner can be asked or the
/// step skipped. There is never a manual-entry control.
///
/// [ReadTipsSheet.show] is the camera's instruction sheet (PU-023).
class ReadTipsSheet extends StatelessWidget {
  const ReadTipsSheet({
    super.key,
    required this.attempts,
    required this.step,
    required this.onRescan,
    this.canAskOwner = false,
    this.onAskOwner,
    this.onSkip,
  });

  final int attempts;
  final TipsStep step;
  final bool canAskOwner;
  final VoidCallback onRescan;
  final VoidCallback? onAskOwner;

  /// Dashboard steps only.
  final VoidCallback? onSkip;

  bool get _cantRead => attempts >= 3;

  /// The prototype's instruction sheet for [step]: a title, three tips and
  /// **Got it** (PU-023, `camera_info_sheet.dart`).
  ///
  /// [sideways]: the phone is held on its side (R53), so the same content
  /// opens as a card turned with the camera's controls, not as a sheet from
  /// the phone's bottom edge.
  static Future<void> show(
    BuildContext context,
    CaptureStep step, {
    bool sideways = false,
  }) {
    final name = switch (step) {
      CaptureStep.dashboardBefore => 'before',
      CaptureStep.pump => 'pump',
      CaptureStep.dashboardAfter => 'after',
    };
    Widget body(BuildContext sheetContext, {required bool handle}) =>
        SingleChildScrollView(
          key: const ValueKey('tips-info'),
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (handle) ...[const _Handle(), const SizedBox(height: 16)],
              Text('fuel.tips.sheet_$name'.tr(), style: _SheetText.title),
              const SizedBox(height: 12),
              for (var i = 1; i <= 3; i++) _Tip('fuel.tips.${name}_$i'.tr()),
              const SizedBox(height: 8),
              FilledButton(
                key: const ValueKey('tips-got-it'),
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(
                      FuelRadius.headerButton,
                    ),
                  ),
                  textStyle: FuelText.button.copyWith(fontSize: 15),
                ),
                onPressed: () => Navigator.of(sheetContext).pop(),
                child: Text('fuel.tips.got_it'.tr()),
              ),
            ],
          ),
        );
    if (sideways) {
      return showDialog<void>(
        context: context,
        useSafeArea: false,
        builder: (dialogContext) => SidewaysLayout(
          child: SafeArea(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 520),
                  child: Material(
                    color: FuelColors.surface,
                    borderRadius: BorderRadius.circular(FuelRadius.sheet),
                    clipBehavior: Clip.antiAlias,
                    child: body(dialogContext, handle: false),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: FuelColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(FuelRadius.sheet),
        ),
      ),
      builder: (sheetContext) =>
          SafeArea(child: body(sheetContext, handle: true)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dashboard = step == TipsStep.dashboard;
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      decoration: const BoxDecoration(
        color: FuelColors.surface,
        borderRadius: BorderRadius.vertical(
          top: Radius.circular(FuelRadius.sheet),
        ),
      ),
      child: SafeArea(
        top: false,
        // The buttons stay in view; the tips scroll when the sheet is short
        // (held sideways, R53) or the text is large.
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    const _Handle(),
                    const SizedBox(height: 16),
                    Text(
                      _cantRead
                          ? 'fuel.tips.cant_read_title'.tr()
                          : 'fuel.tips.title'.tr(),
                      style: _SheetText.title,
                    ),
                    if (_cantRead) ...[
                      const SizedBox(height: 6),
                      Text(
                        'fuel.tips.cant_read_body'.tr(),
                        style: FuelText.body,
                      ),
                    ],
                    const SizedBox(height: 12),
                    const ReadTipsList(),
                    if (_cantRead && !dashboard) ...[
                      const SizedBox(height: 8),
                      Text(
                        'fuel.tips.pump_other_way'.tr(),
                        key: const ValueKey('pump-other-way'),
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          color: FuelColors.textPrimary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const ValueKey('rescan'),
              onPressed: onRescan,
              icon: const Icon(Icons.refresh_rounded),
              label: Text('fuel.tips.rescan'.tr()),
            ),
            if (_cantRead && dashboard) ...[
              if (canAskOwner && onAskOwner != null) ...[
                const SizedBox(height: 8),
                OutlinedButton(
                  key: const ValueKey('ask-owner'),
                  onPressed: onAskOwner,
                  child: Text('fuel.tips.ask_owner'.tr()),
                ),
              ],
              if (onSkip != null) ...[
                const SizedBox(height: 8),
                TextButton(
                  key: const ValueKey('skip'),
                  onPressed: onSkip,
                  child: Text('fuel.tips.skip_step'.tr()),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

/// The general reading tips of the can't-read sheet. "Tap to focus" came
/// with R52 (2026-12-19).
class ReadTipsList extends StatelessWidget {
  const ReadTipsList({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final key in const ['closer', 'focus', 'glare', 'torch', 'steady'])
          _Tip('fuel.tips.$key'.tr()),
      ],
    );
  }
}

abstract final class _SheetText {
  static const title = TextStyle(
    fontFamily: FuelFont.family,
    fontSize: 17,
    fontWeight: FontWeight.w800,
    color: FuelColors.textPrimary,
  );

  static const tip = TextStyle(
    fontFamily: FuelFont.family,
    fontSize: 13.5,
    height: 1.5,
    fontWeight: FontWeight.w500,
    color: Color(0xFF334155),
  );
}

class _Handle extends StatelessWidget {
  const _Handle();

  @override
  Widget build(BuildContext context) => Center(
    child: Container(
      width: 40,
      height: 4,
      decoration: BoxDecoration(
        color: const Color(0xFFE0E0E0),
        borderRadius: BorderRadius.circular(FuelRadius.pill),
      ),
    ),
  );
}

class _Tip extends StatelessWidget {
  const _Tip(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.only(top: 2),
          child: Icon(
            Icons.check_circle_rounded,
            color: FuelColors.primary,
            size: 18,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(child: Text(text, style: _SheetText.tip)),
      ],
    ),
  );
}
