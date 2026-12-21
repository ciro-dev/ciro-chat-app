import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/services/guide_box.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/camera_header.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/fuel_assets.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/fuel_style.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/guide_box_overlay.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/scan_field_chips.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/step_progress.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fuel_ui_test_helpers.dart';

void main() {
  setUpAll(initUiTests);

  Widget dark(Widget child) => ColoredBox(color: Colors.black, child: child);

  testWidgets('chips show each ScanFieldState', (tester) async {
    await pumpUi(
      tester,
      dark(
        const ScanFieldChips(
          fields: [ScanField.liters, ScanField.unitPrice, ScanField.total],
          states: {
            ScanField.liters: ScanFieldState.locked,
            ScanField.unitPrice: ScanFieldState.reading,
          },
        ),
      ),
      scaffold: true,
    );
    expect(find.byKey(const ValueKey('locked')), findsOneWidget);
    expect(find.byKey(const ValueKey('reading')), findsOneWidget);
    expect(find.byKey(const ValueKey('notFound')), findsOneWidget);
    expectNoRawFuelKeys(tester);
  });

  test('the guide box is white while reading and green once locked', () {
    expect(
      GuideBoxPainter(box: GuideBox.dashboard, locked: false).bracketColor,
      Colors.white,
    );
    expect(
      GuideBoxPainter(box: GuideBox.dashboard, locked: true).bracketColor,
      FuelColors.detect,
    );
    expect(
      GuideBoxPainter(
        box: GuideBox.dashboard,
        locked: false,
      ).shouldRepaint(GuideBoxPainter(box: GuideBox.dashboard, locked: true)),
      isTrue,
    );
  });

  testWidgets('the torch icon toggles and is hidden without a callback', (
    tester,
  ) async {
    var taps = 0;
    Widget header({required bool on, VoidCallback? onTorch}) => dark(
      CameraHeader(title: 'T', torchOn: on, onTorch: onTorch, onClose: () {}),
    );
    await pumpUi(
      tester,
      header(on: false, onTorch: () => taps++),
      scaffold: true,
    );
    expect(findSvg(FuelAssets.flashOff), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('torch')));
    expect(taps, 1);
    await pumpUi(
      tester,
      header(on: true, onTorch: () => taps++),
      scaffold: true,
    );
    expect(findSvg(FuelAssets.flashOn), findsOneWidget);
    await pumpUi(tester, header(on: false), scaffold: true);
    expect(find.byKey(const ValueKey('torch')), findsNothing);
  });

  testWidgets('step progress fills the segments up to the current step', (
    tester,
  ) async {
    await pumpUi(tester, const StepProgress(current: 2), scaffold: true);
    Color colorOf(int i) =>
        ((tester
                    .widget<Container>(find.byKey(ValueKey('segment-$i')))
                    .decoration!)
                as BoxDecoration)
            .color!;
    expect(colorOf(1), FuelColors.primary);
    expect(colorOf(2), FuelColors.primary);
    expect(colorOf(3), isNot(FuelColors.primary));
    expect(find.byType(Expanded), findsNWidgets(4));
  });

  for (final locale in kLocales) {
    testWidgets('everything lays out in ${locale.languageCode} at 2x text', (
      tester,
    ) async {
      await pumpUi(
        tester,
        dark(
          Column(
            children: [
              CameraHeader(
                title: tr(locale, 'fuel.capture.pump_title'),
                stepLabel: tr(
                  locale,
                  'fuel.capture.step_label',
                  args: {'n': '2'},
                ),
                onTorch: () {},
                onClose: () {},
              ),
              const ScanFieldChips(
                fields: [
                  ScanField.liters,
                  ScanField.unitPrice,
                  ScanField.total,
                ],
                states: {},
              ),
              const Padding(
                padding: EdgeInsets.all(16),
                child: StepProgress(current: 2, onDark: true),
              ),
            ],
          ),
        ),
        locale: locale,
        textScale: 2,
        width: 320,
        scaffold: true,
      );
      expectNoOverflow(tester);
      expectDirection(tester, locale);
      expectNoRawFuelKeys(tester);
    });
  }
}
