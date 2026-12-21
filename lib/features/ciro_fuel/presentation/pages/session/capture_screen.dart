import 'package:camera/camera.dart' show CameraPreview;
import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../../core/services/system_settings_service.dart';
import '../../../domain/entities/fuel_enums.dart';
import '../../../domain/services/guide_box.dart';
import '../../bloc/capture_cubit_base.dart';
import '../../bloc/capture_state.dart';
import '../../widgets/suspected_photo_banner.dart';
import '../../widgets/camera_header.dart';
import '../../widgets/flow_header.dart';
import '../../widgets/fuel_assets.dart';
import '../../widgets/fuel_error_text.dart';
import '../../widgets/fuel_page_text.dart';
import '../../widgets/fuel_style.dart';
import '../../widgets/guide_box_overlay.dart';
import '../../widgets/read_tips_sheet.dart';
import '../../widgets/scan_field_chips.dart';
import '../../widgets/sideways_layout.dart';
import '../../widgets/step_progress.dart';
import '../../widgets/tap_to_focus.dart';

typedef LockedBuilder<R> =
    Widget Function(BuildContext context, CaptureLocked<R> locked);

/// The camera screen shared by the dashboard and pump steps: the preview with
/// the guide box, the field chips and torch while scanning, the tips when a
/// read fails, the read-only panel once locked, and the permission and error
/// views. There is no gallery button and no way to type a value (FR-021).
class CaptureScreen<C extends CaptureCubitBase<R>, R> extends StatefulWidget {
  const CaptureScreen({
    super.key,
    required this.title,
    required this.step,
    required this.box,
    required this.fields,
    required this.hint,
    required this.tipsStep,
    required this.lockedBuilder,
    this.onClose,
    this.onSkip,
    this.onAskOwner,
    this.previewBuilder,
    this.openSettings,
    this.lockedTitle,
    this.showCiroCode = false,
    this.lockedPage = false,
    this.sideways = false,
  });

  /// The dashboard steps (R53): the driver holds the phone on its side, top
  /// to the left, so the whole cluster fits. The guide box, its cluster
  /// outline, the header and the controls are drawn a quarter turn
  /// clockwise over the camera picture, which stays as the phone sees it;
  /// [box] is on that landscape layout. The review after the lock is
  /// upright as before.
  final bool sideways;

  /// The locked review draws its whole light page, header included (the
  /// step 4 review, PU-050).
  final bool lockedPage;

  final String title;

  /// Step 1: the Ciro code chip, read from the locked photo (PU-021, R38).
  final bool showCiroCode;

  /// Set for the pump step: once locked, the review is a light page with this
  /// title (design/screens.md §8, R-7). Otherwise the review is a sheet over
  /// the photo.
  final String? lockedTitle;

  /// 1-based position in the four-step flow.
  final int step;

  /// The camera step, from [step]: 1 before, 2 pump, 3 after.
  CaptureStep get captureStep => switch (step) {
    1 => CaptureStep.dashboardBefore,
    2 => CaptureStep.pump,
    _ => CaptureStep.dashboardAfter,
  };
  final GuideBox box;
  final List<ScanField> fields;
  final String hint;
  final TipsStep tipsStep;
  final LockedBuilder<R> lockedBuilder;
  final VoidCallback? onClose;
  final VoidCallback? onSkip;
  final VoidCallback? onAskOwner;

  /// Tests replace the real camera preview.
  final Widget Function(BuildContext context, C cubit)? previewBuilder;
  final Future<void> Function()? openSettings;

  @override
  State<CaptureScreen<C, R>> createState() => _CaptureScreenState<C, R>();
}

class _CaptureScreenState<C extends CaptureCubitBase<R>, R>
    extends State<CaptureScreen<C, R>>
    with WidgetsBindingObserver {
  bool _started = false;
  Size _previewSize = Size.zero;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    SystemChrome.setPreferredOrientations(const [DeviceOrientation.portraitUp]);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    SystemChrome.setPreferredOrientations(const []);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final cubit = context.read<C>();
    if (state == AppLifecycleState.inactive ||
        state == AppLifecycleState.paused) {
      cubit.onAppInactive();
    } else if (state == AppLifecycleState.resumed) {
      cubit.onAppResumed();
    }
  }

  void _startOnce(Size size) {
    if (_started || size.isEmpty) return;
    _started = true;
    _previewSize = size;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<C>().start(size);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: FuelColors.camera,
      body: FuelPageText(
        child: LayoutBuilder(
          builder: (context, constraints) {
            _startOnce(constraints.biggest);
            return BlocBuilder<C, CaptureState>(
              builder: (context, state) => _body(context, state),
            );
          },
        ),
      ),
    );
  }

  Widget _body(BuildContext context, CaptureState state) {
    final cubit = context.read<C>();
    final header = SafeArea(
      bottom: false,
      child: CameraHeader(
        title: widget.title,
        stepLabel: 'fuel.capture.step_label'.tr(
          namedArgs: {'n': '${widget.step}'},
        ),
        torchOn: state is CaptureScanning && state.torchOn,
        onTorch: state is CaptureScanning ? cubit.toggleTorch : null,
        onClose: widget.onClose,
      ),
    );

    switch (state) {
      case CaptureInitializing():
        return Stack(
          children: [
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // R53: the phone is still upright while the camera starts.
                  if (widget.sideways) ...[
                    const Icon(
                      Icons.screen_rotation_rounded,
                      color: Colors.white,
                      size: 56,
                    ),
                    const SizedBox(height: 14),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 32),
                      child: Text(
                        'fuel.capture.turn_phone'.tr(),
                        key: const ValueKey('turn-phone'),
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontFamily: FuelFont.family,
                          color: Colors.white,
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                  const CircularProgressIndicator(color: Colors.white),
                  const SizedBox(height: 16),
                  Text(
                    'fuel.capture.starting'.tr(),
                    style: const TextStyle(color: Colors.white70),
                  ),
                ],
              ),
            ),
            header,
          ],
        );
      case CapturePermissionDenied(:final permanently):
        return Stack(
          children: [
            _MessageView(
              icon: Icons.no_photography_outlined,
              title: 'fuel.capture.permission_title'.tr(),
              body: 'fuel.capture.permission_body'.tr(),
              actionLabel: permanently
                  ? 'fuel.capture.open_settings'.tr()
                  : 'fuel.capture.permission_allow'.tr(),
              onAction: permanently
                  ? () async {
                      await (widget.openSettings ??
                          SystemSettingsService().openAppSettings)();
                    }
                  : cubit.retry,
            ),
            header,
          ],
        );
      case CaptureError(:final code):
        return Stack(
          children: [
            _MessageView(
              icon: Icons.error_outline,
              title: fuelErrorMessage(code),
              actionLabel: 'fuel.common.retry'.tr(),
              onAction: cubit.retry,
            ),
            header,
          ],
        );
      case CaptureLocked():
        final locked = state as CaptureLocked<R>;
        if (widget.lockedPage) {
          return ColoredBox(
            color: FuelColors.background,
            child: SafeArea(
              bottom: false,
              child: widget.lockedBuilder(context, locked),
            ),
          );
        }
        final lockedTitle = widget.lockedTitle;
        if (lockedTitle != null) {
          return ColoredBox(
            color: FuelColors.background,
            child: SafeArea(
              bottom: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FlowHeader(
                    title: lockedTitle,
                    stepLabel: 'fuel.capture.step_label'.tr(
                      namedArgs: {'n': '${widget.step}'},
                    ),
                    onClose: widget.onClose,
                  ),
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
                    child: StepProgress(current: widget.step),
                  ),
                  Expanded(child: widget.lockedBuilder(context, locked)),
                ],
              ),
            ),
          );
        }
        // PU-030: the review draws the photo and its sheet; the header sits
        // on the photo.
        return Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: FuelColors.camera),
            Positioned.fill(child: widget.lockedBuilder(context, locked)),
            Align(
              alignment: Alignment.topCenter,
              child: SafeArea(
                bottom: false,
                child: CameraHeader(
                  title: 'fuel.capture.review_title'.tr(),
                  stepLabel: 'fuel.capture.step_label'.tr(
                    namedArgs: {'n': '${widget.step}'},
                  ),
                  onClose: widget.onClose,
                ),
              ),
            ),
          ],
        );
      case CaptureScanning():
      case CaptureReadFailed():
        final scanning = state is CaptureScanning;
        // R52: a tap on the picture focuses there. Above the shading, so the
        // ring shows clearly; under the header and controls, so their taps
        // stay theirs. It works on the picture as the phone sees it, so it
        // is never turned.
        final tapToFocus = Positioned.fill(
          child: TapToFocus(
            onFocus: cubit.focusAt,
            picture: widget.previewBuilder == null
                ? () => cubit.camera.portraitPreviewSize
                : null,
          ),
        );
        final failed = state is CaptureReadFailed;
        final tips = failed
            ? ReadTipsSheet(
                attempts: state.attempts,
                step: widget.tipsStep,
                canAskOwner: state.canAskOwner,
                onRescan: cubit.rescan,
                onAskOwner: widget.onAskOwner,
                onSkip: widget.onSkip,
              )
            : null;
        if (widget.sideways) {
          return Stack(
            fit: StackFit.expand,
            children: [
              _preview(context, cubit),
              SidewaysLayout(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    GuideBoxOverlay(box: widget.box, cluster: true),
                    const _CameraGradient(),
                  ],
                ),
              ),
              if (scanning) tapToFocus,
              SidewaysLayout(
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    Align(alignment: Alignment.topCenter, child: header),
                    if (scanning)
                      _SidewaysHints(
                        hint: widget.hint,
                        fields: widget.fields,
                        states: state.fields,
                        step: widget.captureStep,
                        showCiroCode: widget.showCiroCode,
                        zoomed: state.zoomed,
                        onZoom: cubit.toggleZoom,
                        suspectedAttempt: state.suspectedAttempt,
                        textTooSmall: state.textTooSmall,
                      ),
                    // Under the header, which stays readable; the sheet
                    // scrolls when the text is large.
                    if (tips != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 64),
                        child: Align(
                          alignment: Alignment.bottomCenter,
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 560),
                            child: tips,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          );
        }
        return Stack(
          fit: StackFit.expand,
          children: [
            _preview(context, cubit),
            GuideBoxOverlay(box: widget.box),
            const _CameraGradient(),
            if (scanning) tapToFocus,
            // A loose child of an expanded Stack fills it: without the Align
            // the header's row sat in the middle of the screen, over the
            // odometer (2026-12-19 iPhone test).
            Align(alignment: Alignment.topCenter, child: header),
            if (scanning)
              _ScanningHints(
                box: widget.box,
                previewSize: _previewSize,
                hint: widget.hint,
                fields: widget.fields,
                states: state.fields,
                step: widget.captureStep,
                showCiroCode: widget.showCiroCode,
                zoomed: state.zoomed,
                onZoom: cubit.toggleZoom,
                suspectedAttempt: state.suspectedAttempt,
                textTooSmall: state.textTooSmall,
              ),
            if (tips != null)
              Align(alignment: Alignment.bottomCenter, child: tips),
          ],
        );
    }
  }

  Widget _preview(BuildContext context, C cubit) {
    final custom = widget.previewBuilder;
    if (custom != null) return custom(context, cubit);
    // The camera closes while the scanning state stays on screen (the app in
    // the background), so the preview follows the camera, not the state.
    return ValueListenableBuilder(
      valueListenable: cubit.camera.live,
      builder: (context, controller, _) {
        final picture = cubit.camera.portraitPreviewSize;
        if (controller == null || picture == null) {
          return const SizedBox.shrink();
        }
        return ClipRect(
          child: FittedBox(
            fit: BoxFit.cover,
            child: SizedBox.fromSize(
              size: picture,
              child: CameraPreview(controller),
            ),
          ),
        );
      },
    );
  }
}

class _ScanningHints extends StatelessWidget {
  const _ScanningHints({
    required this.box,
    required this.previewSize,
    required this.hint,
    required this.fields,
    required this.states,
    required this.step,
    required this.showCiroCode,
    required this.zoomed,
    required this.onZoom,
    this.suspectedAttempt = 0,
    this.textTooSmall = false,
  });

  final GuideBox box;
  final Size previewSize;
  final String hint;
  final List<ScanField> fields;
  final Map<ScanField, ScanFieldState> states;
  final CaptureStep step;
  final bool showCiroCode;
  final bool zoomed;
  final VoidCallback onZoom;

  /// After a suspected photo: the message replaces the hint (FR-090).
  final int suspectedAttempt;

  /// The text is too small to read well: the pill says to move closer, and
  /// to tap 2× while the zoom is off (R51).
  final bool textTooSmall;

  @override
  Widget build(BuildContext context) {
    final rect = box.toRect(previewSize);
    return Stack(
      children: [
        if (suspectedAttempt > 0)
          // Grows up from the frame, so a longer text never covers it.
          Positioned(
            left: 20,
            right: 20,
            bottom: previewSize.height - rect.top + 12,
            child: SuspectedPhotoBanner(attempt: suspectedAttempt, step: step),
          )
        else
          Positioned(
            left: 24,
            right: 24,
            top: rect.top - 62,
            child: Center(child: CameraHintPill(hint)),
          ),
        // PU-020: the chips, the automatic-reading pill, then the controls,
        // as the prototype stacks them under the frame.
        Positioned(
          left: 16,
          right: 16,
          bottom: 0,
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ScanFieldChips(
                    fields: fields,
                    states: states,
                    // The code is looked for in the locked photo, so it is
                    // "not yet" while scanning; it never blocks the lock.
                    ciroCodeRead: showCiroCode ? false : null,
                  ),
                  const SizedBox(height: 14),
                  Semantics(
                    liveRegion: textTooSmall,
                    child: CameraHintPill.plain(
                      (textTooSmall
                              ? zoomed
                                    ? 'fuel.capture.move_closer'
                                    : 'fuel.capture.move_closer_zoom'
                              : 'fuel.capture.auto_read')
                          .tr(),
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _ZoomButton(zoomed: zoomed, onZoom: onZoom),
                      const _AutoReadRing(),
                      _TipsButton(step: step),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// The scanning controls held sideways (R53), on the landscape layout: the
/// tips, the automatic-reading ring and the zoom in a column on the right,
/// where the phone's bottom is, and the chips with one message under the
/// cluster. The message is the step's hint, or the move-closer hint (R51),
/// or after a suspected photo its banner (FR-090).
class _SidewaysHints extends StatelessWidget {
  const _SidewaysHints({
    required this.hint,
    required this.fields,
    required this.states,
    required this.step,
    required this.showCiroCode,
    required this.zoomed,
    required this.onZoom,
    this.suspectedAttempt = 0,
    this.textTooSmall = false,
  });

  final String hint;
  final List<ScanField> fields;
  final Map<ScanField, ScanFieldState> states;
  final CaptureStep step;
  final bool showCiroCode;
  final bool zoomed;
  final VoidCallback onZoom;
  final int suspectedAttempt;
  final bool textTooSmall;

  @override
  Widget build(BuildContext context) {
    final pad = MediaQuery.paddingOf(context);
    final Widget message = suspectedAttempt > 0
        ? SuspectedPhotoBanner(attempt: suspectedAttempt, step: step)
        : Semantics(
            liveRegion: textTooSmall,
            child: CameraHintPill.plain(
              textTooSmall
                  ? (zoomed
                            ? 'fuel.capture.move_closer'
                            : 'fuel.capture.move_closer_zoom')
                        .tr()
                  : hint,
            ),
          );
    return Stack(
      children: [
        Positioned(
          top: 0,
          bottom: 0,
          right: pad.right + 16,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              _TipsButton(step: step, sideways: true),
              const SizedBox(height: 18),
              const _AutoReadRing(),
              const SizedBox(height: 18),
              _ZoomButton(zoomed: zoomed, onZoom: onZoom),
            ],
          ),
        ),
        Positioned(
          left: pad.left + 16,
          right: pad.right + 16 + _AutoReadRing.side + 16,
          bottom: pad.bottom + 10,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ScanFieldChips(
                fields: fields,
                states: states,
                ciroCodeRead: showCiroCode ? false : null,
              ),
              const SizedBox(height: 8),
              message,
            ],
          ),
        ),
      ],
    );
  }
}

/// The 1× / 2× toggle (PU-024).
class _ZoomButton extends StatelessWidget {
  const _ZoomButton({required this.zoomed, required this.onZoom});

  final bool zoomed;
  final VoidCallback onZoom;

  @override
  Widget build(BuildContext context) {
    final zoom = zoomed ? '2×' : '1×';
    return CameraGlassButton(
      key: const ValueKey('zoom-toggle'),
      tooltip: 'fuel.capture.zoom'.tr(namedArgs: {'zoom': zoom}),
      onTap: onZoom,
      child: Text(
        zoom,
        style: const TextStyle(
          fontFamily: FuelFont.family,
          color: Colors.white,
          fontSize: 13,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

/// Opens the step's instruction sheet (PU-023).
class _TipsButton extends StatelessWidget {
  const _TipsButton({required this.step, this.sideways = false});

  final CaptureStep step;
  final bool sideways;

  @override
  Widget build(BuildContext context) {
    return CameraGlassButton(
      key: const ValueKey('tips-button'),
      tooltip: 'fuel.tips.title'.tr(),
      onTap: () => ReadTipsSheet.show(context, step, sideways: sideways),
      child: SvgPicture.asset(
        FuelAssets.info,
        width: 22,
        height: 22,
        colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn),
      ),
    );
  }
}

/// The prototype's dark gradient over the preview, top and bottom, so the
/// header and the controls stay readable.
class _CameraGradient extends StatelessWidget {
  const _CameraGradient();

  @override
  Widget build(BuildContext context) => const IgnorePointer(
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0x8C000000),
            Color(0x00000000),
            Color(0x00000000),
            Color(0xA6000000),
          ],
          stops: [0.0, 0.22, 0.72, 1.0],
        ),
      ),
      child: SizedBox.expand(),
    ),
  );
}

/// Where the prototype draws its shutter: a ring that says reading is
/// automatic (FR-022, PU-022, R-5). It cannot be pressed.
class _AutoReadRing extends StatelessWidget {
  const _AutoReadRing();

  static const double side = 76;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: 'fuel.capture.auto_read'.tr(),
      child: ExcludeSemantics(
        child: Container(
          key: const ValueKey('auto-read'),
          width: side,
          height: side,
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 3.5),
          ),
          child: Container(
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: FuelColors.cameraButton,
            ),
            child: const Icon(
              Icons.document_scanner_outlined,
              color: Colors.white,
              size: 28,
            ),
          ),
        ),
      ),
    );
  }
}

class _MessageView extends StatelessWidget {
  const _MessageView({
    required this.icon,
    required this.title,
    required this.actionLabel,
    required this.onAction,
    this.body,
  });

  final IconData icon;
  final String title;
  final String? body;
  final String actionLabel;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: Colors.white, size: 56),
            const SizedBox(height: 16),
            Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (body != null) ...[
              const SizedBox(height: 8),
              Text(
                body!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white70, height: 1.4),
              ),
            ],
            const SizedBox(height: 24),
            FilledButton(
              key: const ValueKey('message-action'),
              style: FilledButton.styleFrom(
                backgroundColor: FuelColors.primary,
              ),
              onPressed: onAction,
              child: Text(actionLabel),
            ),
          ],
        ),
      ),
    );
  }
}
