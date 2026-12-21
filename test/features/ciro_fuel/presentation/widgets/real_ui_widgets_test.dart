import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/car.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/fuel_enums.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/person.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/readings.dart';
import 'package:ciro_chat_app/features/ciro_fuel/domain/entities/station.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/car_tile.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/check_row.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/driver_tile.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/fuel_logo.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/fuel_style.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/fuel_wallet_card.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/locked_values_panel.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/payment_status_chip.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/vehicle_hero_card.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/family_role.dart';
import 'package:ciro_chat_app/features/family_allowance/domain/entities/money.dart';
import 'package:ciro_chat_app/features/family_allowance/presentation/bloc/parent_wallet_cubit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../fuel_ui_test_helpers.dart';

/// The shared widgets of the real UI (design/screens.md §8).
void main() {
  setUpAll(initUiTests);

  Car car({
    String id = 'c1',
    bool tag = true,
    CarRelation relation = CarRelation.owner,
  }) => Car(
    id: id,
    ownerId: 'o1',
    relation: relation,
    owner: const Person(id: 'o1', name: 'Huda'),
    brand: 'Toyota',
    model: 'Camry',
    licensePlate: 'ABC1234',
    vehicleCategory: VehicleCategory.sedan,
    fuelType: FuelType.gasoline95,
    tankCapacityMl: 60000,
    hasTag: tag,
    updatedAt: DateTime.utc(2026, 5, 1),
  );

  const station = Station(
    id: 'st1',
    name: 'Ciro Station Olaya',
    address: 'Olaya St, Riyadh',
    lat: 0,
    lng: 0,
    fuelTypes: {FuelType.gasoline95},
    isActive: true,
  );

  group('wallet card', () {
    Widget card({
      required bool visible,
      VoidCallback? onToggle,
      VoidCallback? onTopUp,
      bool figures = true,
    }) => SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: FuelWalletCard(
        state: ParentWalletState(
          loaded: true,
          wallet: ParentWallet(accountId: 'a', balance: const Money(125050)),
        ),
        visible: visible,
        onToggleVisibility: onToggle ?? () {},
        onTopUp: onTopUp ?? () {},
        spentHalalas: figures ? 15050 : null,
        litersMl: figures ? 60250 : null,
      ),
    );

    testWidgets('the eye hides the balance and the month together', (
      tester,
    ) async {
      var toggles = 0;
      await pumpUi(
        tester,
        card(visible: false, onToggle: () => toggles++),
        scaffold: true,
      );
      // PU-092 (replaces R-10): all three are masked, with their units.
      expect(find.textContaining('****', findRichText: true), findsNWidgets(3));
      expect(find.textContaining('1,250'), findsNothing);
      expect(find.textContaining('150.50'), findsNothing);
      expect(find.textContaining('60.25'), findsNothing);
      await tester.tap(find.byKey(const ValueKey('balance-toggle')));
      expect(toggles, 1);

      await pumpUi(tester, card(visible: true), scaffold: true);
      expect(
        find.textContaining('1,250.50', findRichText: true),
        findsOneWidget,
      );
      expect(find.textContaining('150.50', findRichText: true), findsOneWidget);
      expect(find.textContaining('60.25', findRichText: true), findsOneWidget);
      expect(find.textContaining('****', findRichText: true), findsNothing);
    });

    testWidgets('no figures for a user with no car of their own', (
      tester,
    ) async {
      await pumpUi(tester, card(visible: true, figures: false), scaffold: true);
      expect(find.byKey(const ValueKey('month-spent')), findsNothing);
      expect(find.byKey(const ValueKey('month-liters')), findsNothing);
    });

    testWidgets('Top up calls back; no bank marks, the Ciro logo', (
      tester,
    ) async {
      var topUps = 0;
      await pumpUi(
        tester,
        card(visible: false, onTopUp: () => topUps++),
        scaffold: true,
      );
      await tester.tap(find.byKey(const ValueKey('top-up')));
      expect(topUps, 1);
      expect(find.byType(FuelLogo), findsOneWidget);
      for (final mark in ['mada', 'VISA', 'Rajhi', 'الراجحي']) {
        expect(find.textContaining(mark), findsNothing, reason: mark);
      }
    });

    for (final locale in kLocales) {
      testWidgets('lays out in ${locale.languageCode} at 2x', (tester) async {
        await pumpUi(
          tester,
          card(visible: true),
          locale: locale,
          textScale: 2,
          scaffold: true,
        );
        expectNoOverflow(tester);
        expectDirection(tester, locale);
        expectNoRawFuelKeys(tester);
      });
    }
  });

  group('check rows', () {
    testWidgets('ok is green with a check, warning is amber with "!"', (
      tester,
    ) async {
      await pumpUi(
        tester,
        const RowsCard(
          children: [
            CheckRow(
              key: ValueKey('ok'),
              icon: Icons.speed,
              title: 'Odometer',
              value: Text('84,300 km'),
            ),
            CheckRow(
              key: ValueKey('warn'),
              icon: Icons.speed,
              title: 'Price',
              value: Text('2.40 SAR'),
              status: CheckStatus.warning,
            ),
          ],
        ),
        scaffold: true,
      );
      Color valueColor(String text) =>
          DefaultTextStyle.of(tester.element(find.text(text))).style.color!;
      expect(valueColor('84,300 km'), FuelColors.primary);
      expect(valueColor('2.40 SAR'), FuelColors.warning);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('ok')),
          matching: find.byIcon(Icons.check_rounded),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('warn')),
          matching: find.byIcon(Icons.priority_high_rounded),
        ),
        findsOneWidget,
      );
      expect(find.byType(Divider), findsOneWidget);
    });
  });

  group('pump review', () {
    const reading = PumpReading(
      litersMl: 44720,
      litersDecimals: 2,
      unitPriceMilli: 2330,
      totalHalalas: 10420,
    );

    Widget panel({
      bool priceChecked = false,
      Set<PumpWarning> warnings = const {},
    }) => LockedValuesPanel.pump(
      pumpReading: reading,
      carFuelType: FuelType.gasoline95,
      evidencePath: '/nonexistent.jpg',
      onRescan: () {},
      onContinue: () {},
      priceChecked: priceChecked,
      warnings: warnings,
    );

    testWidgets('no price list, no price-match row', (tester) async {
      await pumpUi(tester, panel(), scaffold: true);
      expect(find.byKey(const ValueKey('price-match')), findsNothing);
      expect(
        find.text(tr(const Locale('en'), 'fuel.capture.photo_read')),
        findsOneWidget,
      );
    });

    testWidgets('a checked price says it matches the published price', (
      tester,
    ) async {
      await pumpUi(tester, panel(priceChecked: true), scaffold: true);
      expect(find.byKey(const ValueKey('price-match')), findsOneWidget);
      expect(
        find.text(tr(const Locale('en'), 'fuel.capture.price_match_ok')),
        findsOneWidget,
      );
    });

    testWidgets('a price mismatch turns its rows amber (FR-042)', (
      tester,
    ) async {
      await pumpUi(
        tester,
        panel(priceChecked: true, warnings: {PumpWarning.priceMismatch}),
        scaffold: true,
      );
      expect(
        find.text(tr(const Locale('en'), 'fuel.capture.price_match_no')),
        findsOneWidget,
      );
      // The unit price row and the price-match row.
      expect(find.byIcon(Icons.priority_high_rounded), findsNWidgets(2));
    });
  });

  group('dashboard review', () {
    testWidgets('lists the car, odometer, range and station; no gauge (R-3)', (
      tester,
    ) async {
      await pumpUi(
        tester,
        LockedValuesPanel.dashboard(
          dashboardReading: const DashboardReading(
            odometerKm: 84300,
            dteKm: 300,
          ),
          evidencePath: '/x.jpg',
          onRescan: () {},
          onContinue: () {},
          car: car(),
          station: station,
          capturedAt: DateTime(2026, 5, 1, 9, 41),
        ),
        scaffold: true,
      );
      expect(find.textContaining('Toyota Camry'), findsOneWidget);
      expect(find.textContaining('84,300'), findsOneWidget);
      expect(find.text('300 km'), findsOneWidget);
      expect(find.text('Ciro Station Olaya'), findsOneWidget);
      expect(find.textContaining('9:41'), findsOneWidget);
      expect(find.textContaining('gauge'), findsNothing);
      expectNoRawFuelKeys(tester);
    });
  });

  group('cards', () {
    for (final locale in kLocales) {
      testWidgets('hero and station cards in ${locale.languageCode} at 2x', (
        tester,
      ) async {
        await pumpUi(
          tester,
          SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                VehicleHeroCard(car: car()),
                const SizedBox(height: 12),
                const StationCard(station: station),
              ],
            ),
          ),
          locale: locale,
          textScale: 2,
          scaffold: true,
        );
        expect(find.text('Toyota Camry'), findsOneWidget);
        expect(find.text('ABC1234'), findsOneWidget);
        expect(find.byKey(const ValueKey('fuel-chip')), findsOneWidget);
        expect(find.text('Ciro Station Olaya'), findsOneWidget);
        expectNoOverflow(tester);
        expectDirection(tester, locale);
        expectNoRawFuelKeys(tester);
      });
    }

    testWidgets('a car card keeps the tile keys and taps through', (
      tester,
    ) async {
      var taps = 0;
      await pumpUi(
        tester,
        Center(
          child: CarCard(car: car(tag: false), onTap: () => taps++),
        ),
        scaffold: true,
      );
      expect(find.byKey(const ValueKey('no-tag-c1')), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('car-tile-c1')));
      expect(taps, 1);
    });

    testWidgets('a driven car card names its owner', (tester) async {
      await pumpUi(
        tester,
        Center(
          child: CarCard(
            car: car(relation: CarRelation.driver),
            onTap: () {},
          ),
        ),
        scaffold: true,
      );
      expect(find.byKey(const ValueKey('car-owner-c1')), findsOneWidget);
    });

    testWidgets('a driver card shows one chip per category (R-11)', (
      tester,
    ) async {
      await pumpUi(
        tester,
        const Center(
          child: DriverCard(
            person: Person(id: 'd1', name: 'Sara'),
            categories: [OwnershipCategory.family, OwnershipCategory.business],
          ),
        ),
        scaffold: true,
      );
      expect(find.text('Sara'), findsOneWidget);
      expect(find.byType(CategoryChip), findsNWidgets(2));
      expect(
        find.text(
          tr(const Locale('en'), 'fuel.cars.ownership_category.family'),
        ),
        findsOneWidget,
      );
    });
  });

  testWidgets('an inline status keeps its key and label', (tester) async {
    await pumpUi(
      tester,
      const Center(
        child: PaymentStatusChip(PaymentStatus.pending, inline: true),
      ),
      scaffold: true,
    );
    expect(find.byKey(const ValueKey('payment-pending')), findsOneWidget);
    expect(
      find.text(tr(const Locale('en'), 'fuel.payment_status.pending')),
      findsOneWidget,
    );
  });
}
