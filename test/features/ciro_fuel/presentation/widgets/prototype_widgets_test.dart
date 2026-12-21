import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/person.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/flow_header.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/fuel_assets.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/fuel_style.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/masked_value.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/payment_status_chip.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/read_tips_sheet.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/scan_field_chips.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/vehicle_hero_card.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fuel_ui_test_helpers.dart';

/// The shared widgets of the prototype UI (design/screens.md §9, T280).
void main() {
  setUpAll(initUiTests);

  const en = Locale('en');

  Car car() => Car(
    id: 'c1',
    ownerId: 'o1',
    relation: CarRelation.owner,
    owner: const Person(id: 'o1', name: 'Huda'),
    brand: 'Toyota',
    model: 'Camry',
    licensePlate: 'ABC1234',
    vehicleCategory: VehicleCategory.sedan,
    fuelType: FuelType.gasoline95,
    tankCapacityMl: 60000,
    hasTag: true,
    updatedAt: DateTime.utc(2026, 5, 1),
  );

  group('MaskedValue', () {
    testWidgets('masked: four stars and the unit, never the number', (
      tester,
    ) async {
      await pumpUi(
        tester,
        const Center(
          child: MaskedValue(text: '1,250.50', unit: 'SAR', masked: true),
        ),
        scaffold: true,
      );
      expect(find.textContaining('1,250.50', findRichText: true), findsNothing);
      expect(find.textContaining('****', findRichText: true), findsOneWidget);
      expect(find.textContaining('SAR', findRichText: true), findsOneWidget);
    });

    testWidgets('shown: the number and the unit', (tester) async {
      await pumpUi(
        tester,
        const Center(
          child: MaskedValue(text: '1,250.50', unit: 'SAR', masked: false),
        ),
        scaffold: true,
      );
      expect(
        find.textContaining('1,250.50', findRichText: true),
        findsOneWidget,
      );
      expect(find.textContaining('****', findRichText: true), findsNothing);
    });
  });

  group('ScanFieldChips', () {
    Widget chips({bool? ciroCodeRead}) => Container(
      color: FuelColors.camera,
      padding: const EdgeInsets.all(16),
      child: ScanFieldChips(
        fields: const [ScanField.odometer, ScanField.dte],
        states: const {ScanField.odometer: ScanFieldState.locked},
        ciroCodeRead: ciroCodeRead,
      ),
    );

    Finder ciroChip() => find.byKey(const ValueKey('chip-ciro-code'));

    testWidgets('no gauge chip; no Ciro code chip when ciroCodeRead is null', (
      tester,
    ) async {
      await pumpUi(tester, chips(), scaffold: true);
      expect(find.byKey(const ValueKey('chip-odometer')), findsOneWidget);
      expect(find.byKey(const ValueKey('chip-dte')), findsOneWidget);
      expect(ciroChip(), findsNothing);
      expect(find.text(tr(en, 'fuel.capture.row_gauge')), findsNothing);
      expect(find.text(tr(en, 'fuel.capture.gauge_title')), findsNothing);
    });

    testWidgets('the Ciro code chip is neutral until read, then green', (
      tester,
    ) async {
      await pumpUi(tester, chips(ciroCodeRead: false), scaffold: true);
      expect(ciroChip(), findsOneWidget);
      expect(
        find.descendant(
          of: ciroChip(),
          matching: find.byKey(const ValueKey('notFound')),
        ),
        findsOneWidget,
      );
      expect(find.text(tr(en, 'fuel.capture.field_ciro_code')), findsOneWidget);

      await pumpUi(tester, chips(ciroCodeRead: true), scaffold: true);
      expect(
        find.descendant(
          of: ciroChip(),
          matching: find.byKey(const ValueKey('locked')),
        ),
        findsOneWidget,
      );
      final box = tester.widget<Container>(
        find.descendant(of: ciroChip(), matching: find.byType(Container)).first,
      );
      expect((box.decoration! as BoxDecoration).color, FuelColors.detect);
    });

    testWidgets('the Ciro code chip comes first', (tester) async {
      await pumpUi(tester, chips(ciroCodeRead: true), scaffold: true);
      final ciro = tester.getCenter(ciroChip());
      final odometer = tester.getCenter(
        find.byKey(const ValueKey('chip-odometer')),
      );
      // Start side first: left of the odometer chip in English.
      expect(ciro.dx, lessThan(odometer.dx));
    });
  });

  group('VehicleHeroCard', () {
    testWidgets('no car yet: the tag prompt and the generic car picture', (
      tester,
    ) async {
      await pumpUi(
        tester,
        const SingleChildScrollView(child: VehicleHeroCard()),
        scaffold: true,
      );
      expect(find.text(tr(en, 'fuel.start.identify_car')), findsOneWidget);
      expect(findSvg(FuelAssets.carSide), findsOneWidget);
      expect(find.byKey(const ValueKey('plate-chip')), findsNothing);
      expect(find.byKey(const ValueKey('fuel-chip')), findsNothing);
    });

    testWidgets('a car: name without a year, the plate and the fuel chip', (
      tester,
    ) async {
      await pumpUi(
        tester,
        SingleChildScrollView(child: VehicleHeroCard(car: car())),
        scaffold: true,
      );
      expect(find.text('Toyota Camry'), findsOneWidget);
      expect(find.text('ABC1234'), findsOneWidget);
      expect(find.byKey(const ValueKey('fuel-chip')), findsOneWidget);
      expect(find.text(tr(en, 'fuel.start.your_car')), findsOneWidget);
      expect(find.text(tr(en, 'fuel.start.identify_car')), findsNothing);
    });
  });

  group('FlowHeader', () {
    testWidgets('Back shows only when onBack is set', (tester) async {
      var backs = 0;
      var closes = 0;
      await pumpUi(
        tester,
        FlowHeader(
          title: 'New fueling',
          stepLabel: 'Step 1 of 4',
          onBack: () => backs++,
          onClose: () => closes++,
        ),
        scaffold: true,
      );
      await tester.tap(find.byKey(const ValueKey('header-back')));
      await tester.tap(find.byKey(const ValueKey('header-close')));
      expect((backs, closes), (1, 1));

      await pumpUi(
        tester,
        FlowHeader(title: 'Review data', onClose: () {}),
        scaffold: true,
      );
      expect(find.byKey(const ValueKey('header-back')), findsNothing);
      expect(find.byKey(const ValueKey('header-close')), findsOneWidget);
    });

    testWidgets('header buttons are 44 px', (tester) async {
      await pumpUi(
        tester,
        FlowHeader(title: 'New fueling', onBack: () {}, onClose: () {}),
        scaffold: true,
      );
      expect(
        tester.getSize(find.byKey(const ValueKey('header-close'))),
        const Size(FuelSizes.headerButton, FuelSizes.headerButton),
      );
    });
  });

  group('ReadTipsSheet.show', () {
    Widget opener(CaptureStep step) => Builder(
      builder: (context) => Center(
        child: TextButton(
          key: const ValueKey('open'),
          onPressed: () => ReadTipsSheet.show(context, step),
          child: const Text('open'),
        ),
      ),
    );

    const tips = {
      CaptureStep.dashboardBefore: 'before',
      CaptureStep.pump: 'pump',
      CaptureStep.dashboardAfter: 'after',
    };

    for (final MapEntry(key: step, value: name) in tips.entries) {
      testWidgets('$step: its title, three tips and Got it', (tester) async {
        await pumpUi(tester, opener(step), scaffold: true);
        await tester.tap(find.byKey(const ValueKey('open')));
        await tester.pumpAndSettle();
        expect(find.text(tr(en, 'fuel.tips.sheet_$name')), findsOneWidget);
        for (var i = 1; i <= 3; i++) {
          expect(find.text(tr(en, 'fuel.tips.${name}_$i')), findsOneWidget);
        }
        await tester.tap(find.byKey(const ValueKey('tips-got-it')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('tips-info')), findsNothing);
      });
    }
  });

  group('PaymentStatusChip', () {
    testWidgets('completed says "Paid automatically" with a check', (
      tester,
    ) async {
      await pumpUi(
        tester,
        const Center(child: PaymentStatusChip(PaymentStatus.completed)),
        scaffold: true,
      );
      final chip = find.byKey(const ValueKey('payment-completed'));
      expect(
        find.descendant(
          of: chip,
          matching: find.text(tr(en, 'fuel.result.paid_auto')),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: chip, matching: find.byIcon(Icons.check_rounded)),
        findsOneWidget,
      );
    });

    testWidgets('other statuses keep their labels', (tester) async {
      await pumpUi(
        tester,
        const Center(child: PaymentStatusChip(PaymentStatus.failed)),
        scaffold: true,
      );
      expect(find.text(tr(en, 'fuel.payment_status.failed')), findsOneWidget);
      expect(find.text(tr(en, 'fuel.result.paid_auto')), findsNothing);
    });
  });

  for (final locale in kLocales) {
    testWidgets('all of them lay out in ${locale.languageCode} at 2x', (
      tester,
    ) async {
      await pumpUi(
        tester,
        SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FlowHeader(
                title: tr(locale, 'fuel.start.title'),
                stepLabel: tr(locale, 'fuel.start.subtitle'),
                onBack: () {},
                onClose: () {},
              ),
              const VehicleHeroCard(),
              VehicleHeroCard(car: car()),
              Container(
                color: FuelColors.camera,
                child: const ScanFieldChips(
                  fields: [ScanField.odometer, ScanField.dte],
                  states: {},
                  ciroCodeRead: true,
                ),
              ),
              const Center(child: PaymentStatusChip(PaymentStatus.completed)),
              const Center(
                child: MaskedValue(text: '1,250.50', unit: 'SAR', masked: true),
              ),
            ],
          ),
        ),
        locale: locale,
        textScale: 2,
        width: 360,
        scaffold: true,
      );
      expectNoOverflow(tester);
      expectDirection(tester, locale);
      expectNoRawFuelKeys(tester);
    });
  }
}
