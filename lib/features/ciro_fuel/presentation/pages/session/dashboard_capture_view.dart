import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../core/theme/app_constants.dart';
import '../../../domain/entities/car.dart';
import '../../../domain/entities/fuel_enums.dart';
import '../../../domain/entities/fuel_session.dart';
import '../../../domain/entities/readings.dart';
import '../../../domain/entities/station.dart';
import '../../bloc/capture_state.dart';
import '../../bloc/dashboard_capture_cubit.dart';
import '../../widgets/fuel_assets.dart';
import '../../widgets/gauge_picker.dart';
import '../../widgets/locked_values_panel.dart';
import '../../widgets/pump_warning_list.dart';
import '../../widgets/read_tips_sheet.dart';
import '../../widgets/step_four_review.dart';
import '../../widgets/suspected_photo_banner.dart';
import 'capture_screen.dart';

/// Step 1 (dashboard before, with the tank level) and step 3 (dashboard
/// after): scan the odometer and D.T.E., and on step 1 the fuel gauge when
/// [gaugeReading] is on (design/screens.md §8, R-2, R-6, FR-048).
/// The cubit comes from the session host.
class DashboardCaptureView extends StatelessWidget {
  const DashboardCaptureView({
    super.key,
    required this.mode,
    this.onClose,
    this.onSkip,
    this.onAskOwner,
    this.previewBuilder,
    this.capacityMl,
    this.askTankLevel,
    this.car,
    this.station,
    this.session,
    this.tankLevelBeforeMl,
    this.gaugeReading = AppConstants.kFuelGaugeReading,
    this.sideways = AppConstants.kFuelSidewaysDashboard,
  });

  /// The phone is held on its side and the whole cluster's outline is drawn
  /// (R53). Must match [DashboardCaptureCubit.sidewaysEnabled].
  final bool sideways;

  /// Step 1 reads the fuel gauge (FR-048): a taller box, a gauge chip and
  /// hint, and the read level instead of the pick. Must match
  /// [DashboardCaptureCubit.gaugeReadingEnabled].
  final bool gaugeReading;

  /// Step 3: the pump values and the saved step 1 reading, for the step 4
  /// review (PU-051).
  final FuelSession? session;

  /// Picked at step 1 on this phone.
  final int? tankLevelBeforeMl;

  final DashboardCaptureMode mode;
  final VoidCallback? onClose;
  final VoidCallback? onSkip;
  final VoidCallback? onAskOwner;

  /// The car's tank, for the gauge picker.
  final int? capacityMl;

  /// Shows the gauge picker: always at step 1; at step 3 only when this
  /// phone has no level from step 1. `null` means "as the mode says".
  final bool? askTankLevel;

  /// Shown as rows of the review sheet when known.
  final Car? car;
  final Station? station;
  final Widget Function(BuildContext, DashboardCaptureCubit)? previewBuilder;

  @override
  Widget build(BuildContext context) {
    final before = mode == DashboardCaptureMode.before;
    final readsGauge = before && gaugeReading;
    return CaptureScreen<DashboardCaptureCubit, DashboardReading>(
      title: before
          ? 'fuel.capture.dashboard_before_title'.tr()
          : 'fuel.capture.dashboard_after_title'.tr(),
      step: before ? 1 : 3,
      box: dashboardGuideBox(readsGauge: readsGauge, sideways: sideways),
      fields: [
        ScanField.odometer,
        ScanField.dte,
        if (readsGauge) ScanField.fuelGauge,
      ],
      hint: sideways
          ? 'fuel.capture.hint_dashboard_sideways'.tr()
          : !before
          ? 'fuel.capture.hint_dashboard_after'.tr()
          : readsGauge
          ? 'fuel.capture.hint_dashboard_gauge'.tr()
          : 'fuel.capture.hint_dashboard'.tr(),
      showCiroCode: before,
      lockedPage: !before,
      sideways: sideways,
      tipsStep: TipsStep.dashboard,
      onClose: onClose,
      onSkip: onSkip,
      onAskOwner: onAskOwner,
      previewBuilder: previewBuilder,
      lockedBuilder: (context, locked) {
        final cubit = context.read<DashboardCaptureCubit>();
        final submit = locked.submit;
        // A gauge the camera read is the level: shown, never picked (FR-048).
        final readGauge = before ? locked.reading.gauge : null;
        final askGauge =
            (askTankLevel ?? before) && !locked.stepSent && readGauge == null;
        final needsGauge = askGauge && locked.gauge == null;
        final suspected = locked.reading.photoSuspected;
        final review = locked.review != ReviewMark.none;
        final notice = suspected
            ? SuspectedPhotoNotice(ownerReview: review)
            : null;
        final gauge = readGauge != null
            ? GaugeReadRow(level: readGauge, capacityMl: capacityMl)
            : askGauge
            ? GaugePicker(
                capacityMl: capacityMl,
                selected: locked.gauge,
                onPick: cubit.pickGauge,
                beforeFueling: !before,
              )
            : null;
        if (!before) {
          return StepFourReview(
            reading: locked.reading,
            evidencePath: locked.evidence.filePath,
            warnings: locked.warnings,
            session: session,
            car: car,
            station: station,
            tankLevelBeforeMl: tankLevelBeforeMl,
            capacityMl: capacityMl,
            gauge: gauge,
            stepSent: locked.stepSent,
            sending: submit is SubmitSending,
            error: submit is SubmitFailed ? submit.code : null,
            onConfirm: needsGauge ? null : cubit.submit,
            onRetake: cubit.rescan,
            onClose: onClose,
            notice: notice,
          );
        }
        return LockedValuesPanel.dashboard(
          dashboardReading: locked.reading,
          evidencePath: locked.evidence.filePath,
          capturedAt: locked.evidence.capturedAt,
          warnings: locked.warnings,
          car: car,
          station: station,
          onRescan: cubit.rescan,
          onContinue: needsGauge ? null : cubit.submit,
          sending: submit is SubmitSending,
          error: submit is SubmitFailed ? submit.code : null,
          continueLabel: locked.stepSent
              ? 'fuel.capture.finish'.tr()
              : before
              ? 'fuel.capture.next_start_fueling'.tr()
              : null,
          continueSvg: before ? FuelAssets.fuel : null,
          hideRescan: locked.stepSent,
          gauge: gauge,
          photoSuspected: suspected,
          ownerReview: review,
          slots: [
            ?notice,
            PumpWarningList(warnings: locked.warnings),
          ],
        );
      },
    );
  }
}
