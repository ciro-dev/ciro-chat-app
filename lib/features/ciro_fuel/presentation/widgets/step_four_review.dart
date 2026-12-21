import 'dart:io';

import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';

import '../../../family_allowance/domain/entities/money.dart';
import '../../../family_allowance/presentation/widgets/money_text.dart';
import '../../domain/entities/car.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_failure.dart';
import '../../domain/entities/fuel_session.dart';
import '../../domain/entities/readings.dart';
import '../../domain/entities/station.dart';
import '../../domain/rules/liters_display.dart';
import 'check_row.dart';
import 'evidence_image.dart';
import 'flow_header.dart';
import 'fuel_assets.dart';
import 'fuel_error_text.dart';
import 'fuel_style.dart';
import 'gauge_picker.dart';
import 'locked_values_panel.dart' show ReviewButtons;
import 'pump_warning_list.dart';

/// The step 4 review (PU-050–PU-053), after the dashboard-after photo
/// locks: three tabs over the three photos, a data card for the photo shown,
/// then **Confirm data**, which sends the after step and finishes (FR-047),
/// and **Retake**, which retakes the after photo only. The before and pump
/// tabs are read-only: those steps were sent from their own reviews.
class StepFourReview extends StatefulWidget {
  const StepFourReview({
    super.key,
    required this.reading,
    required this.evidencePath,
    required this.onConfirm,
    required this.onRetake,
    this.warnings = const {},
    this.session,
    this.car,
    this.station,
    this.tankLevelBeforeMl,
    this.capacityMl,
    this.gauge,
    this.stepSent = false,
    this.sending = false,
    this.error,
    this.onClose,
    this.notice,
  });

  /// The odometer after fueling, just read.
  final DashboardReading reading;
  final String evidencePath;

  /// `null` disables Confirm (a gauge to pick first).
  final VoidCallback? onConfirm;
  final VoidCallback onRetake;
  final Set<PumpWarning> warnings;

  /// The pump values and the saved step 1 reading (R40); `null` shows "—".
  final FuelSession? session;
  final Car? car;
  final Station? station;

  /// Picked at step 1 on this phone.
  final int? tankLevelBeforeMl;
  final int? capacityMl;

  /// The fallback gauge row when this phone has no step 1 level.
  final Widget? gauge;

  /// Only `complete` is left: the button says **Finish** (FR-047).
  final bool stepSent;
  final bool sending;
  final FuelErrorCode? error;
  final VoidCallback? onClose;

  /// Under the warnings, such as the suspected photo notice (FR-092).
  final Widget? notice;

  @override
  State<StepFourReview> createState() => _StepFourReviewState();
}

class _StepFourReviewState extends State<StepFourReview> {
  /// The photo just taken comes first.
  static const _after = 2;
  int _index = _after;
  late final PageController _pages = PageController(initialPage: _after);

  @override
  void dispose() {
    _pages.dispose();
    super.dispose();
  }

  void _select(int i) {
    if (i == _index) return;
    setState(() => _index = i);
    _pages.animateToPage(
      i,
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeInOut,
    );
  }

  static const _dash = '—';

  String _km(int km) => 'fuel.capture.km_value'.tr(
    namedArgs: {'value': NumberFormat.decimalPattern().format(km)},
  );

  String _liters(int ml) =>
      '${LitersDisplay.format(ml)} ${'fuel.common.liters'.tr()}';

  CheckStatus _known(Object? v) =>
      v == null ? CheckStatus.none : CheckStatus.ok;

  List<Widget> _beforeRows() {
    final c = widget.car;
    final before = widget.session?.readings.before;
    final level = widget.tankLevelBeforeMl;
    final cap = widget.capacityMl;
    String? gauge;
    if (level != null) {
      // The camera's reading when this phone kept it, else the eighth the
      // level is for (a picked quarter is one too).
      final read =
          before?.gauge ?? (cap == null ? null : gaugeLevelOf(level, cap));
      gauge = [
        if (read != null) gaugeLevelLabel(read),
        _liters(level),
      ].join(' · ');
    }
    final code = before?.ciroCodeMatches == true
        ? 'fuel.capture.verified'.tr()
        : before?.ciroCodeRead == true
        ? 'fuel.capture.ciro_code_read'.tr()
        : null;
    return [
      CheckRow(
        svg: FuelAssets.car,
        title: 'fuel.capture.row_car'.tr(),
        status: _known(c),
        value: Text(
          c == null ? _dash : '${c.brand} ${c.model} · ${c.licensePlate}',
        ),
      ),
      CheckRow(
        svg: FuelAssets.road,
        title: 'fuel.capture.odometer_before'.tr(),
        status: _known(before),
        value: Text(before == null ? _dash : _km(before.odometerKm)),
      ),
      CheckRow(
        svg: FuelAssets.indicator,
        title: 'fuel.capture.gauge_before'.tr(),
        status: _known(gauge),
        value: Text(gauge ?? _dash),
      ),
      CheckRow(
        svg: FuelAssets.qr,
        title: 'fuel.capture.ciro_code'.tr(),
        status: _known(code),
        value: Text(code ?? _dash),
      ),
    ];
  }

  List<Widget> _pumpRows() {
    final s = widget.session;
    final total = s?.totalHalalas;
    final liters = s?.litersMl;
    final price = s?.unitPriceMilli;
    final published = s?.publishedPriceMilli;
    final mismatch =
        widget.warnings.contains(PumpWarning.priceMismatch) ||
        (price != null && published != null && price != published);
    return [
      CheckRow(
        svg: FuelAssets.wallet,
        title: 'fuel.capture.total'.tr(),
        status: _known(total),
        value: total == null ? const Text(_dash) : MoneyText(Money(total)),
      ),
      CheckRow(
        svg: FuelAssets.drop,
        title: 'fuel.capture.liters'.tr(),
        status: _known(liters),
        value: Text(liters == null ? _dash : _liters(liters)),
      ),
      CheckRow(
        svg: FuelAssets.fuel,
        title: 'fuel.capture.unit_price'.tr(),
        status: _known(price),
        value: price == null
            ? const Text(_dash)
            : price % 10 == 0
            ? MoneyText(Money(price ~/ 10))
            : Text(
                '${LitersDisplay.format(price, decimals: 3)} '
                "${'fuel.common.sar'.tr()}",
              ),
      ),
      if (price != null && published != null)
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

  List<Widget> _afterRows() {
    final liters = widget.session?.litersMl;
    final st = widget.station;
    return [
      CheckRow(
        svg: FuelAssets.road,
        title: 'fuel.capture.odometer_after'.tr(),
        status:
            widget.warnings.contains(PumpWarning.odometerDrop) ||
                widget.warnings.contains(PumpWarning.odometerBelowRegistered)
            ? CheckStatus.warning
            : CheckStatus.ok,
        value: Text(_km(widget.reading.odometerKm)),
      ),
      CheckRow(
        svg: FuelAssets.drop,
        title: 'fuel.capture.liters_added'.tr(),
        status: _known(liters),
        value: Text(liters == null ? _dash : '+${_liters(liters)}'),
      ),
      ?widget.gauge,
      CheckRow(
        svg: FuelAssets.greenPin,
        title: 'fuel.capture.row_station'.tr(),
        status: CheckStatus.none,
        value: Text(st?.name ?? _dash),
      ),
      CheckRow(
        svg: FuelAssets.car,
        title: 'fuel.capture.documentation'.tr(),
        value: Text('fuel.capture.all_documented'.tr()),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final rows = switch (_index) {
      0 => _beforeRows(),
      1 => _pumpRows(),
      _ => _afterRows(),
    };
    final error = widget.error;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FlowHeader(
          title: 'fuel.capture.step4_title'.tr(),
          stepLabel: 'fuel.capture.step_label'.tr(namedArgs: {'n': '4'}),
          onClose: widget.onClose,
        ),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 4, 18, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _StepTabs(selected: _index, onSelect: _select),
                const SizedBox(height: 18),
                _PhotoCarousel(
                  controller: _pages,
                  selected: _index,
                  onPageChanged: (i) => setState(() => _index = i),
                  verificationId: widget.session?.id,
                  afterPath: widget.evidencePath,
                ),
                const SizedBox(height: 20),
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
                const SizedBox(height: 14),
                RowsCard(children: rows),
                ?widget.notice,
                PumpWarningList(warnings: widget.warnings),
                if (error != null) ...[
                  const SizedBox(height: 10),
                  FuelErrorText(error),
                ],
              ],
            ),
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: FuelSizes.bottomBar,
            child: widget.stepSent
                ? ReviewButtons(
                    primaryKey: const ValueKey('finish'),
                    label: 'fuel.capture.finish'.tr(),
                    onPressed: widget.onConfirm,
                    sending: widget.sending,
                  )
                : ReviewButtons(
                    label: 'fuel.capture.confirm_data'.tr(),
                    onPressed: widget.onConfirm,
                    sending: widget.sending,
                    onRetake: widget.onRetake,
                  ),
          ),
        ),
      ],
    );
  }
}

const _tabKeys = ['tab-before', 'tab-pump', 'tab-after'];

String _tabLabel(int i) => switch (i) {
  0 => 'fuel.capture.tab_before'.tr(),
  1 => 'fuel.capture.tab_pump'.tr(),
  _ => 'fuel.capture.tab_after'.tr(),
};

/// The prototype's step bar, one tab per photo.
class _StepTabs extends StatelessWidget {
  const _StepTabs({required this.selected, required this.onSelect});

  final int selected;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < 3; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: Semantics(
              button: true,
              selected: i == selected,
              child: InkWell(
                key: ValueKey(_tabKeys[i]),
                onTap: () => onSelect(i),
                borderRadius: BorderRadius.circular(8),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Column(
                    children: [
                      Text(
                        _tabLabel(i),
                        textAlign: TextAlign.center,
                        maxLines: 2,
                        style: TextStyle(
                          fontFamily: FuelFont.family,
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: i == selected
                              ? FuelColors.primary
                              : FuelColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        height: 4.5,
                        decoration: BoxDecoration(
                          color: i == selected
                              ? FuelColors.primary
                              : FuelColors.primary.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(FuelRadius.pill),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// The three photos, swiped in step with the tabs. The before and pump
/// photos come from the server (R40); the after photo is still on the phone.
class _PhotoCarousel extends StatelessWidget {
  const _PhotoCarousel({
    required this.controller,
    required this.selected,
    required this.onPageChanged,
    required this.verificationId,
    required this.afterPath,
  });

  final PageController controller;
  final int selected;
  final ValueChanged<int> onPageChanged;
  final String? verificationId;
  final String afterPath;

  Widget _photo(int i) {
    final id = verificationId;
    if (i == 2) {
      return Image.file(
        File(afterPath),
        key: const ValueKey('evidence'),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => const _NoPhoto(),
      );
    }
    if (id == null) return const _NoPhoto();
    return EvidenceImage(
      verificationId: id,
      step: i == 0 ? CaptureStep.dashboardBefore : CaptureStep.pump,
      height: null,
    );
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(FuelRadius.card),
      child: Container(
        height: 185,
        color: FuelColors.textPrimary,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Semantics(
              label: 'fuel.capture.evidence'.tr(),
              image: true,
              child: PageView.builder(
                key: const ValueKey('step4-photos'),
                controller: controller,
                itemCount: 3,
                onPageChanged: onPageChanged,
                itemBuilder: (_, i) => _photo(i),
              ),
            ),
            PositionedDirectional(
              top: 12,
              start: 12,
              child: _Badge(
                dark: true,
                child: Text('${selected + 1}/3 · ${_tabLabel(selected)}'),
              ),
            ),
            PositionedDirectional(
              top: 12,
              end: 12,
              child: _Badge(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text('fuel.capture.photo_read'.tr()),
                    const SizedBox(width: 4),
                    const Icon(
                      Icons.check_rounded,
                      size: 15,
                      color: FuelColors.primary,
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

class _Badge extends StatelessWidget {
  const _Badge({required this.child, this.dark = false});

  final Widget child;
  final bool dark;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
    decoration: BoxDecoration(
      color: dark ? const Color(0x8C000000) : FuelColors.surface,
      borderRadius: BorderRadius.circular(FuelRadius.pill),
    ),
    child: DefaultTextStyle.merge(
      style: TextStyle(
        fontFamily: FuelFont.family,
        fontSize: 11.5,
        fontWeight: FontWeight.w700,
        color: dark ? Colors.white : FuelColors.primary,
      ),
      child: child,
    ),
  );
}

class _NoPhoto extends StatelessWidget {
  const _NoPhoto();

  @override
  Widget build(BuildContext context) => const ColoredBox(
    color: FuelColors.textPrimary,
    child: Center(
      child: Icon(Icons.image_outlined, color: Colors.white54, size: 40),
    ),
  );
}
