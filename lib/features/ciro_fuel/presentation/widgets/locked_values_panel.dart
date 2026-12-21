import 'dart:io';

import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../family_allowance/domain/entities/money.dart';
import '../../../family_allowance/presentation/widgets/money_text.dart';
import '../../domain/entities/car.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_failure.dart';
import '../../domain/entities/readings.dart';
import '../../domain/entities/station.dart';
import '../../domain/rules/liters_display.dart';
import 'check_row.dart';
import 'fuel_assets.dart';
import 'fuel_error_text.dart';
import 'fuel_labels.dart';
import 'fuel_style.dart';
import 'gauge_picker.dart';
import 'value_marks_overlay.dart';

/// The read-only result of a locked step (FR-021): the values as check rows
/// (design/screens.md §8, R-3, R-7), **Rescan** and **Continue**. There is no
/// text field: the driver cannot type or correct a value.
///
/// The dashboard steps show it as a sheet over the photo; the pump step shows
/// it as a light page with the photo on top.
class LockedValuesPanel extends StatelessWidget {
  const LockedValuesPanel.dashboard({
    super.key,
    required DashboardReading this.dashboardReading,
    required this.evidencePath,
    required this.onRescan,
    required this.onContinue,
    this.sending = false,
    this.error,
    this.slots = const [],
    this.continueLabel,
    this.hideRescan = false,
    this.warnings = const {},
    this.capturedAt,
    this.car,
    this.station,
    this.gauge,
    this.continueSvg,
    this.photoSuspected = false,
    this.ownerReview = false,
  }) : pumpReading = null,
       carFuelType = null,
       priceChecked = false;

  /// The pump step: liters at the precision read, price and total in SAR with
  /// 2 decimals, and the car's fuel type.
  const LockedValuesPanel.pump({
    super.key,
    required PumpReading this.pumpReading,
    required this.carFuelType,
    required this.evidencePath,
    required this.onRescan,
    required this.onContinue,
    this.sending = false,
    this.error,
    this.slots = const [],
    this.continueLabel,
    this.hideRescan = false,
    this.warnings = const {},
    this.capturedAt,
    this.priceChecked = false,
    this.continueSvg,
    this.photoSuspected = false,
    this.ownerReview = false,
  }) : dashboardReading = null,
       car = null,
       station = null,
       gauge = null;

  final DashboardReading? dashboardReading;
  final PumpReading? pumpReading;
  final FuelType? carFuelType;
  final String evidencePath;
  final VoidCallback onRescan;

  /// `null` disables Continue (the gauge is not picked yet, for example).
  final VoidCallback? onContinue;
  final bool sending;
  final FuelErrorCode? error;

  /// Warnings, the gauge picker: shown between the values and the buttons.
  final List<Widget> slots;
  final String? continueLabel;

  /// After the step went through only Finish is left.
  final bool hideRescan;

  /// Turns the matching rows amber (FR-042).
  final Set<PumpWarning> warnings;
  final DateTime? capturedAt;

  /// The session's car and station, as rows of the dashboard review.
  final Car? car;
  final Station? station;

  /// The published price was known, so the price-match row can say whether
  /// the pump agrees with it (R-8).
  final bool priceChecked;

  /// Dashboard: the fuel gauge row (a [GaugePicker]), between the range and
  /// the location (PU-030).
  final Widget? gauge;

  /// A prototype SVG after the Continue label, such as the fuel pump.
  final String? continueSvg;

  /// The photo looked like a photo of a screen: not "Data verified", not a
  /// "Live camera photo" (FR-092, PU-030).
  final bool photoSuspected;

  /// With [photoSuspected]: the fueling needs the owner's review.
  final bool ownerReview;

  /// Nothing needs a second look (PU-030).
  bool get _verified => warnings.isEmpty && !photoSuspected;

  bool get _isPump => pumpReading != null;

  CheckStatus _status(PumpWarning w) =>
      warnings.contains(w) ? CheckStatus.warning : CheckStatus.ok;

  List<Widget> _rows() {
    final d = dashboardReading;
    if (d != null) {
      final c = car;
      final st = station;
      // "Matches" only for a code known to match the session's car (PU-032).
      final code = d.ciroCodeMatches == true
          ? 'fuel.capture.matches'.tr()
          : d.ciroCodeRead
          ? 'fuel.capture.ciro_code_read'.tr()
          : null;
      final vehicle = [
        if (c != null) '${c.brand} ${c.model}',
        if (c != null) c.licensePlate,
        ?code,
      ];
      return [
        if (vehicle.isNotEmpty)
          CheckRow(
            key: const ValueKey('row-vehicle'),
            svg: FuelAssets.car,
            title: 'fuel.capture.row_car'.tr(),
            status: code != null ? CheckStatus.ok : CheckStatus.none,
            value: Text(vehicle.join(' · ')),
          ),
        CheckRow(
          svg: FuelAssets.road,
          title: 'fuel.capture.odometer'.tr(),
          status:
              warnings.contains(PumpWarning.odometerDrop) ||
                  warnings.contains(PumpWarning.odometerBelowRegistered)
              ? CheckStatus.warning
              : CheckStatus.ok,
          value: Text(_km(d.odometerKm)),
        ),
        if (d.dteKm != null)
          CheckRow(
            svg: FuelAssets.fuel,
            title: 'fuel.capture.range'.tr(),
            value: Text(_km(d.dteKm!)),
          ),
        ?gauge,
        if (st != null)
          CheckRow(
            svg: FuelAssets.greenPin,
            title: 'fuel.capture.row_station'.tr(),
            status: CheckStatus.none,
            value: Text(st.name),
          ),
      ];
    }
    final r = pumpReading!;
    final priceIsWhole = r.unitPriceMilli % 10 == 0;
    final mismatch = warnings.contains(PumpWarning.priceMismatch);
    return [
      CheckRow(
        svg: FuelAssets.wallet,
        title: 'fuel.capture.total'.tr(),
        status: _status(PumpWarning.totalMismatch),
        value: MoneyText(Money(r.totalHalalas)),
      ),
      CheckRow(
        svg: FuelAssets.drop,
        title: 'fuel.capture.liters'.tr(),
        status: _status(PumpWarning.litersOverTank),
        value: Text(
          '${LitersDisplay.format(r.litersMl, decimals: r.litersDecimals)} '
          "${'fuel.common.liters'.tr()}",
        ),
      ),
      CheckRow(
        svg: FuelAssets.fuel,
        title: 'fuel.capture.unit_price'.tr(),
        status: _status(PumpWarning.priceMismatch),
        value: priceIsWhole
            ? MoneyText(Money(r.unitPriceMilli ~/ 10))
            : Text(
                '${LitersDisplay.format(r.unitPriceMilli, decimals: 3)} '
                "${'fuel.common.sar'.tr()}",
              ),
      ),
      if (carFuelType != null)
        CheckRow(
          svg: FuelAssets.greenFuel,
          title: 'fuel.capture.fuel_type'.tr(),
          status: _status(PumpWarning.stationFuelUnsupported),
          value: Text(fuelTypeLabel(carFuelType!)),
        ),
      if (priceChecked)
        CheckRow(
          key: const ValueKey('price-match'),
          svg: FuelAssets.shield,
          title: 'fuel.capture.price_match'.tr(),
          status: mismatch ? CheckStatus.warning : CheckStatus.ok,
          value: Text(
            mismatch
                ? 'fuel.capture.price_match_no'.tr()
                : 'fuel.capture.price_match_ok'.tr(),
          ),
        ),
    ];
  }

  static String _km(int km) => 'fuel.capture.km_value'.tr(
    namedArgs: {'value': NumberFormat.decimalPattern().format(km)},
  );

  /// The labels on the photo: one per value read (PU-032).
  Map<MarkedValue, String> _markLabels(DashboardReading d) {
    final c = car;
    return {
      MarkedValue.odometer: _km(d.odometerKm),
      if (d.dteKm != null) MarkedValue.dte: _km(d.dteKm!),
      if (d.gauge != null) MarkedValue.fuelGauge: gaugeLevelLabel(d.gauge!),
      MarkedValue.ciroCode: d.ciroCodeMatches == true && c != null
          ? '${c.brand} ${c.model}'
          : 'fuel.capture.field_ciro_code'.tr(),
    };
  }

  String _subtitle(BuildContext context) {
    final at = capturedAt;
    if (at == null || _isPump) return 'fuel.capture.locked_hint'.tr();
    final key = !photoSuspected
        ? 'fuel.capture.live_photo'
        : ownerReview
        ? 'fuel.capture.suspected_photo_line'
        : 'fuel.capture.suspected_photo_own_line';
    return key.tr(
      namedArgs: {
        'time': DateFormat.jm(context.locale.toString()).format(at.toLocal()),
      },
    );
  }

  Widget _heading(BuildContext context) {
    if (_isPump) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'fuel.capture.check_title'.tr(),
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: FuelColors.textPrimary,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            'fuel.capture.check_hint'.tr(),
            style: const TextStyle(
              fontSize: 12.5,
              fontWeight: FontWeight.w500,
              color: FuelColors.textSecondary,
            ),
          ),
        ],
      );
    }
    // "Data verified" only when nothing needs a second look (PU-030).
    final title = Text(
      _verified
          ? 'fuel.capture.locked_title'.tr()
          : 'fuel.capture.check_title'.tr(),
      style: _isPump
          ? const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)
          : const TextStyle(
              fontSize: 17.5,
              fontWeight: FontWeight.w700,
              color: FuelColors.textPrimary,
            ),
    );
    final subtitle = Text(
      _subtitle(context),
      style: TextStyle(
        fontSize: _isPump ? 14 : 12.5,
        fontWeight: FontWeight.w500,
        color: FuelColors.textSecondary,
      ),
    );
    if (_isPump) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [title, subtitle],
      );
    }
    return Row(
      children: [
        StatusCircle(warning: !_verified, size: 46),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [title, subtitle],
          ),
        ),
      ],
    );
  }

  Widget _buttons() => ReviewButtons(
    label: continueLabel ?? 'fuel.common.continue'.tr(),
    svg: continueSvg,
    onPressed: onContinue,
    sending: sending,
    onRetake: hideRescan ? null : onRescan,
  );

  @override
  Widget build(BuildContext context) {
    final d = dashboardReading;
    if (d == null) return _pumpPage(context);
    // PU-030: the photo across the top 44 %, a rounded sheet over the
    // bottom 62 %.
    return LayoutBuilder(
      builder: (context, constraints) {
        final h = constraints.maxHeight;
        return Stack(
          children: [
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: h * 0.44,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  ValueMarksOverlay(
                    path: evidencePath,
                    marks: d.marks,
                    labels: _markLabels(d),
                  ),
                  const IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0x99000000),
                            Color(0x00000000),
                            Color(0x59000000),
                          ],
                          stops: [0.0, 0.45, 1.0],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              height: h * 0.62,
              child: DecoratedBox(
                decoration: const BoxDecoration(
                  color: FuelColors.background,
                  borderRadius: BorderRadius.vertical(
                    top: Radius.circular(FuelRadius.sheet),
                  ),
                ),
                child: Column(
                  children: [
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(18, 22, 18, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _heading(context),
                            const SizedBox(height: 18),
                            RowsCard(children: _rows()),
                            ...slots,
                            if (error != null) ...[
                              const SizedBox(height: 10),
                              FuelErrorText(error!),
                            ],
                          ],
                        ),
                      ),
                    ),
                    SafeArea(
                      top: false,
                      child: Padding(
                        padding: FuelSizes.bottomBar,
                        child: _buttons(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// The pump review (PU-052): a light page with the photo, the data card,
  /// and the buttons at its foot.
  Widget _pumpPage(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _PhotoCard(path: evidencePath),
                const SizedBox(height: 20),
                _heading(context),
                const SizedBox(height: 14),
                RowsCard(children: _rows()),
                ...slots,
                if (error != null) ...[
                  const SizedBox(height: 10),
                  FuelErrorText(error!),
                ],
              ],
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(padding: FuelSizes.bottomBar, child: _buttons()),
        ),
      ],
    );
  }
}

/// The pump photo with the "photo read" badge (real UI's pump review).
class _PhotoCard extends StatelessWidget {
  const _PhotoCard({required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(FuelRadius.card),
      child: SizedBox(
        height: 185,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Semantics(
              label: 'fuel.capture.evidence'.tr(),
              image: true,
              child: Image.file(
                File(path),
                key: const ValueKey('evidence'),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => const ColoredBox(
                  color: FuelColors.camera,
                  child: Center(
                    child: Icon(
                      Icons.image_outlined,
                      color: Colors.white54,
                      size: 40,
                    ),
                  ),
                ),
              ),
            ),
            PositionedDirectional(
              top: 12,
              end: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: FuelColors.surface,
                  borderRadius: BorderRadius.circular(FuelRadius.pill),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.check_rounded,
                      size: 16,
                      color: FuelColors.primary,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'fuel.capture.photo_read'.tr(),
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: FuelColors.primary,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The prototype's review buttons: a 54 px primary and, unless [onRetake] is
/// `null`, a 52 px white **Retake**, both with radius 16.
class ReviewButtons extends StatelessWidget {
  const ReviewButtons({
    super.key,
    required this.label,
    required this.onPressed,
    this.primaryKey = const ValueKey('continue'),
    this.svg,
    this.sending = false,
    this.onRetake,
  });

  final String label;

  /// `null` disables the primary button.
  final VoidCallback? onPressed;
  final Key primaryKey;

  /// A prototype SVG after the label; a check mark without one.
  final String? svg;
  final bool sending;
  final VoidCallback? onRetake;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(FuelRadius.reviewButton),
    );
    final svg = this.svg;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: FuelSizes.reviewPrimary,
          child: FilledButton(
            key: primaryKey,
            onPressed: sending ? null : onPressed,
            style: FilledButton.styleFrom(
              backgroundColor: FuelColors.primary,
              foregroundColor: Colors.white,
              shape: shape,
              textStyle: FuelText.button.copyWith(fontSize: 16),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Flexible(
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                if (sending)
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                else if (svg != null)
                  SvgPicture.asset(
                    svg,
                    width: 20,
                    height: 20,
                    colorFilter: const ColorFilter.mode(
                      Colors.white,
                      BlendMode.srcIn,
                    ),
                  )
                else
                  const Icon(Icons.check_rounded, size: 20),
              ],
            ),
          ),
        ),
        if (onRetake != null) ...[
          const SizedBox(height: 10),
          SizedBox(
            height: FuelSizes.reviewSecondary,
            child: OutlinedButton(
              key: const ValueKey('rescan'),
              onPressed: sending ? null : onRetake,
              style: OutlinedButton.styleFrom(
                backgroundColor: FuelColors.surface,
                foregroundColor: FuelColors.textPrimary,
                side: const BorderSide(color: FuelColors.border),
                shape: shape,
                textStyle: FuelText.button.copyWith(fontSize: 15.5),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      'fuel.capture.retake'.tr(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  SvgPicture.asset(
                    FuelAssets.exchange,
                    width: 20,
                    height: 20,
                    colorFilter: const ColorFilter.mode(
                      FuelColors.textPrimary,
                      BlendMode.srcIn,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ],
    );
  }
}
