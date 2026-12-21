import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/ocr_snapshot.dart';
import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/value_mark_mapper.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/value_mark.dart';
import 'package:flutter_test/flutter_test.dart';

/// R39: a box in the upright crop's pixels → fractions of the evidence photo
/// (the whole frame turned upright by the same rotation).
void main() {
  // A 1280 × 720 landscape buffer; the guide box crop inside it.
  const crop = IntRect.fromLTWH(200, 100, 400, 200);
  // 10, 20 from the upright crop's top-left; 50 × 30.
  const box = IntRect.fromLTWH(10, 20, 50, 30);

  ValueMark? map(int rotation, {IntRect c = crop, IntRect b = box}) =>
      ValueMarkMapper.toPhoto(
        MarkedValue.odometer,
        b,
        crop: c,
        bufferWidth: 1280,
        bufferHeight: 720,
        rotationDegrees: rotation,
      );

  void expectMark(ValueMark? m, double l, double t, double w, double h) {
    expect(m, isNotNull);
    expect(m!.value, MarkedValue.odometer);
    expect(m.left, closeTo(l, 1e-9));
    expect(m.top, closeTo(t, 1e-9));
    expect(m.width, closeTo(w, 1e-9));
    expect(m.height, closeTo(h, 1e-9));
  }

  test('rotation 0: the crop offset is added, the photo is 1280 × 720', () {
    expectMark(map(0), 210 / 1280, 120 / 720, 50 / 1280, 30 / 720);
  });

  test('rotation 90: the photo is 720 × 1280', () {
    // The crop turned clockwise sits at (720 − 300, 200) in the upright frame.
    expectMark(map(90), 430 / 720, 220 / 1280, 50 / 720, 30 / 1280);
  });

  test('rotation 270: the photo is 720 × 1280', () {
    // The crop turned counter-clockwise sits at (100, 1280 − 600).
    expectMark(map(270), 110 / 720, 700 / 1280, 50 / 720, 30 / 1280);
  });

  test('a box that leaves the photo is dropped, not clamped', () {
    expect(
      map(
        0,
        c: const IntRect.fromLTWH(1000, 600, 280, 120),
        b: const IntRect.fromLTWH(250, 100, 50, 40),
      ),
      isNull,
    );
    expect(map(0, b: const IntRect.fromLTWH(-250, 0, 10, 10)), isNull);
    expect(map(0, b: const IntRect.fromLTWH(0, 0, 0, 10)), isNull);
  });

  test('ValueMark rejects fractions outside 0–1', () {
    expect(
      ValueMark.fromFractions(
        MarkedValue.dte,
        left: 0.9,
        top: 0,
        width: 0.2,
        height: 0.1,
      ),
      isNull,
    );
    expect(
      ValueMark.fromFractions(
        MarkedValue.dte,
        left: 0.8,
        top: 0.9,
        width: 0.2,
        height: 0.1,
      ),
      isNotNull,
    );
  });
}
