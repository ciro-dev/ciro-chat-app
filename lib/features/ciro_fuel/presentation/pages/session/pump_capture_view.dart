import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../domain/entities/fuel_enums.dart';
import '../../../domain/entities/readings.dart';
import '../../../domain/services/guide_box.dart';
import '../../bloc/capture_state.dart';
import '../../bloc/pump_capture_cubit.dart';
import '../../widgets/locked_values_panel.dart';
import '../../widgets/pump_warning_list.dart';
import '../../widgets/read_tips_sheet.dart';
import '../../widgets/suspected_photo_banner.dart';
import 'capture_screen.dart';

/// Step 2, after fueling: scan liters, price and total on the pump display,
/// then review them on a light page (design/screens.md §8, R-2, R-7).
class PumpCaptureView extends StatelessWidget {
  const PumpCaptureView({super.key, this.onClose, this.previewBuilder});

  final VoidCallback? onClose;
  final Widget Function(BuildContext, PumpCaptureCubit)? previewBuilder;

  @override
  Widget build(BuildContext context) {
    return CaptureScreen<PumpCaptureCubit, PumpReading>(
      title: 'fuel.capture.pump_title'.tr(),
      step: 2,
      lockedTitle: 'fuel.capture.pump_review_title'.tr(),
      box: GuideBox.pump,
      fields: const [ScanField.liters, ScanField.unitPrice, ScanField.total],
      hint: 'fuel.capture.hint_pump'.tr(),
      tipsStep: TipsStep.pump,
      onClose: onClose,
      previewBuilder: previewBuilder,
      lockedBuilder: (context, locked) {
        final cubit = context.read<PumpCaptureCubit>();
        final suspected = locked.reading.photoSuspected;
        final review = locked.review != ReviewMark.none;
        return LockedValuesPanel.pump(
          pumpReading: locked.reading,
          carFuelType: locked.carFuelType,
          evidencePath: locked.evidence.filePath,
          capturedAt: locked.evidence.capturedAt,
          warnings: locked.warnings,
          priceChecked: locked.priceChecked,
          onRescan: cubit.rescan,
          onContinue: cubit.submit,
          continueLabel: 'fuel.capture.next_photograph_odometer'.tr(),
          sending: locked.submit is SubmitSending,
          error: locked.submit is SubmitFailed
              ? (locked.submit as SubmitFailed).code
              : null,
          photoSuspected: suspected,
          ownerReview: review,
          slots: [
            if (suspected) SuspectedPhotoNotice(ownerReview: review),
            PumpWarningList(warnings: locked.warnings),
          ],
        );
      },
    );
  }
}
