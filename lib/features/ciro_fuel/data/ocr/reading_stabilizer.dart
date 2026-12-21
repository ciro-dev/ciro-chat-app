import '../../domain/entities/fuel_enums.dart';
import 'dashboard_text_parser.dart';
import 'pump_text_parser.dart';

/// What one processed frame did to the stabilizer.
class StabilizerStep<C> {
  const StabilizerStep({
    required this.fields,
    required this.changed,
    this.locked,
    required this.frame,
  });

  final Map<ScanField, ScanFieldState> fields;

  /// True when [fields] differ from the previous step (UI rebuilds only then).
  final bool changed;

  /// Set on the frame the lock happens; that frame is the third equal frame.
  final C? locked;

  /// 1-based number of processed frames since the last reset.
  final int frame;
}

/// Turns per-frame candidates into field states and a lock (R9).
///
/// **Lock**: every required field holds the same value in the same 3
/// consecutive processed frames. A frame with no value for a field breaks its
/// streak. Optional fields (D.T.E., the fuel gauge) become required once read
/// in any of the last 3 frames; if the required fields have been stable for 6
/// frames while an optional one still is not, it locks without the unstable
/// ones. Stable optional fields are kept.
class ReadingStabilizer<C> {
  ReadingStabilizer({
    required Set<ScanField> required,
    Set<ScanField> optional = const {},
    required Map<ScanField, Object?> Function(C) extract,
    required C Function(Map<ScanField, Object?> stable, C latest) finish,
    this.streakToLock = 3,
    this.optionalGiveUp = 6,
  }) : _required = required,
       _optional = optional,
       _extract = extract,
       _finish = finish;

  /// Dashboard: odometer, with D.T.E. optional. With [readGauge] (step 1,
  /// R48), the fuel gauge is optional too, by the same rule (FR-048).
  static ReadingStabilizer<DashboardCandidate> dashboard({
    bool readGauge = false,
  }) => ReadingStabilizer<DashboardCandidate>(
    required: {ScanField.odometer},
    optional: {ScanField.dte, if (readGauge) ScanField.fuelGauge},
    extract: (c) => {
      ScanField.odometer: c.odometerKm,
      ScanField.dte: c.dteKm,
      if (readGauge) ScanField.fuelGauge: c.gauge?.eighths,
    },
    // The boxes are the locking frame's (R39).
    finish: (stable, latest) {
      final dte = stable[ScanField.dte] as int?;
      final eighths = stable[ScanField.fuelGauge] as int?;
      final g = latest.gauge;
      return DashboardCandidate(
        odometerKm: stable[ScanField.odometer]! as int,
        dteKm: dte,
        gauge: eighths == null || g == null || g.eighths != eighths ? null : g,
        odometerBox: latest.odometerBox,
        dteBox: dte == null ? null : latest.dteBox,
      );
    },
  );

  /// Pump: liters, unit price and total, all required.
  static ReadingStabilizer<PumpCandidate> pump() =>
      ReadingStabilizer<PumpCandidate>(
        required: {ScanField.liters, ScanField.unitPrice, ScanField.total},
        extract: (c) => {
          ScanField.liters: c.litersMl,
          ScanField.unitPrice: c.unitPriceMilli,
          ScanField.total: c.totalHalalas,
        },
        finish: (stable, latest) => PumpCandidate(
          litersMl: stable[ScanField.liters]! as int,
          litersDecimals: latest.litersDecimals,
          unitPriceMilli: stable[ScanField.unitPrice]! as int,
          totalHalalas: stable[ScanField.total]! as int,
          litersBox: latest.litersBox,
          unitPriceBox: latest.unitPriceBox,
          totalBox: latest.totalBox,
        ),
      );

  final Set<ScanField> _required;
  final Set<ScanField> _optional;
  final Map<ScanField, Object?> Function(C) _extract;
  final C Function(Map<ScanField, Object?>, C) _finish;
  final int streakToLock;
  final int optionalGiveUp;

  final Map<ScanField, Object?> _value = {};
  final Map<ScanField, int> _streak = {};
  final Map<ScanField, List<bool>> _seen = {};
  Map<ScanField, ScanFieldState>? _last;
  int _frame = 0;
  bool _done = false;

  Iterable<ScanField> get _all => [..._required, ..._optional];

  int get frames => _frame;

  /// Feeds the next processed frame. [candidate] is `null` when the parser
  /// found nothing. The caller stops feeding after a lock; [reset] starts over.
  StabilizerStep<C> add(C? candidate) {
    _frame++;
    final values = candidate == null
        ? const <ScanField, Object?>{}
        : _extract(candidate);

    for (final f in _all) {
      final v = values[f];
      if (v == null) {
        _value[f] = null;
        _streak[f] = 0;
      } else if (_value[f] == v) {
        _streak[f] = (_streak[f] ?? 0) + 1;
      } else {
        _value[f] = v;
        _streak[f] = 1;
      }
      final window = _seen.putIfAbsent(f, () => <bool>[]);
      window.add(v != null);
      if (window.length > 3) window.removeAt(0);
    }

    // Optional fields join the required set once seen in the last 3 frames.
    final required = <ScanField>{
      ..._required,
      for (final f in _optional)
        if (_seen[f]!.any((s) => s)) f,
    };

    bool stable(ScanField f) => (_streak[f] ?? 0) >= streakToLock;

    var lock = required.every(stable);
    if (!lock) {
      final base = _required.every((f) => (_streak[f] ?? 0) >= optionalGiveUp);
      if (base && _optional.isNotEmpty) lock = true;
    }

    if (lock && candidate != null) {
      _done = true;
      // On a give-up, an optional field that is stable is still kept: a
      // flickering gauge must not cost a steady D.T.E. (FR-048).
      final stableValues = <ScanField, Object?>{
        for (final f in _required) f: _value[f],
        for (final f in _optional) f: stable(f) ? _value[f] : null,
      };
      final fields = <ScanField, ScanFieldState>{
        for (final f in _required) f: ScanFieldState.locked,
        for (final f in _optional)
          if (stableValues[f] != null) f: ScanFieldState.locked,
      };
      final step = StabilizerStep<C>(
        fields: fields,
        changed: !_sameFields(fields),
        locked: _finish(stableValues, candidate),
        frame: _frame,
      );
      _last = fields;
      return step;
    }

    final fields = <ScanField, ScanFieldState>{
      for (final f in required)
        f: values[f] == null ? ScanFieldState.notFound : ScanFieldState.reading,
    };
    final step = StabilizerStep<C>(
      fields: fields,
      changed: !_sameFields(fields),
      frame: _frame,
    );
    _last = fields;
    return step;
  }

  bool get isLocked => _done;

  bool _sameFields(Map<ScanField, ScanFieldState> next) {
    final prev = _last;
    if (prev == null || prev.length != next.length) return false;
    for (final e in next.entries) {
      if (prev[e.key] != e.value) return false;
    }
    return true;
  }

  /// Clears every streak, as after Rescan.
  void reset() {
    _value.clear();
    _streak.clear();
    _seen.clear();
    _last = null;
    _frame = 0;
    _done = false;
  }
}
