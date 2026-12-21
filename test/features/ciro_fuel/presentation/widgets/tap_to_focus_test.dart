import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/tap_to_focus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('TapToFocus.coverPoint', () {
    const view = Size(400, 800);

    test('a picture of the same shape maps straight across', () {
      expect(
        TapToFocus.coverPoint(
          const Offset(100, 600),
          view,
          const Size(200, 400),
        ),
        const Offset(0.25, 0.75),
      );
    });

    test('a wider picture is cropped evenly left and right', () {
      // 720 × 1280 drawn over 400 × 800: scaled to 450 × 800, 25 px cut
      // off each side.
      const picture = Size(720, 1280);
      expect(
        TapToFocus.coverPoint(const Offset(200, 400), view, picture),
        const Offset(0.5, 0.5),
      );
      final left = TapToFocus.coverPoint(Offset.zero, view, picture);
      expect(left.dx, closeTo(25 / 450, 1e-9));
      expect(left.dy, 0);
      final right = TapToFocus.coverPoint(
        const Offset(400, 800),
        view,
        picture,
      );
      expect(right.dx, closeTo(425 / 450, 1e-9));
      expect(right.dy, 1);
    });

    test('a taller picture is cropped evenly top and bottom', () {
      // 400 × 1000 over 400 × 800: 100 px cut off the top and the bottom.
      final p = TapToFocus.coverPoint(
        const Offset(0, 0),
        view,
        const Size(400, 1000),
      );
      expect(p, const Offset(0, 0.1));
    });

    test('stays inside (0, 0)–(1, 1), and an empty size gives the middle', () {
      expect(
        TapToFocus.coverPoint(const Offset(-50, 900), view, view),
        const Offset(0, 1),
      );
      expect(
        TapToFocus.coverPoint(const Offset(10, 10), Size.zero, view),
        const Offset(0.5, 0.5),
      );
    });
  });

  group('the layer', () {
    Future<List<Offset>> pumpLayer(
      WidgetTester tester, {
      Size? picture,
      bool still = false,
    }) async {
      tester.view.physicalSize = const Size(800, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final taps = <Offset>[];
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(disableAnimations: still),
          child: Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: SizedBox(
                width: 400,
                height: 800,
                child: TapToFocus(
                  onFocus: taps.add,
                  picture: picture == null ? null : () => picture,
                ),
              ),
            ),
          ),
        ),
      );
      return taps;
    }

    double ringOpacity(WidgetTester tester) => tester
        .widget<Opacity>(
          find.descendant(
            of: find.byType(FocusRing),
            matching: find.byType(Opacity),
          ),
        )
        .opacity;

    testWidgets('a tap reports the picture point and rings the spot', (
      tester,
    ) async {
      final taps = await pumpLayer(tester, picture: const Size(720, 1280));
      final topLeft = tester.getTopLeft(find.byType(TapToFocus));
      await tester.tapAt(topLeft + const Offset(200, 200));
      await tester.pump();
      expect(taps, hasLength(1));
      expect(taps.single.dx, closeTo(0.5, 1e-9));
      expect(taps.single.dy, closeTo(0.25, 1e-9));
      final ring = find.byType(FocusRing);
      expect(ring, findsOneWidget);
      expect(
        tester.getCenter(ring),
        offsetMoreOrLessEquals(topLeft + const Offset(200, 200)),
      );
      expect(ringOpacity(tester), 1);
      await tester.pump(FocusRing.shown);
      expect(ringOpacity(tester), 0);
    });

    testWidgets('a second tap moves the ring and starts it again', (
      tester,
    ) async {
      final taps = await pumpLayer(tester);
      final topLeft = tester.getTopLeft(find.byType(TapToFocus));
      await tester.tapAt(topLeft + const Offset(100, 100));
      await tester.pump(FocusRing.shown);
      await tester.tapAt(topLeft + const Offset(300, 700));
      await tester.pump();
      expect(taps, [const Offset(0.25, 0.125), const Offset(0.75, 0.875)]);
      expect(find.byType(FocusRing), findsOneWidget);
      expect(
        tester.getCenter(find.byType(FocusRing)),
        offsetMoreOrLessEquals(topLeft + const Offset(300, 700)),
      );
      expect(ringOpacity(tester), 1);
      await tester.pumpAndSettle();
    });

    testWidgets('with animations off the ring does not grow, then hides', (
      tester,
    ) async {
      await pumpLayer(tester, still: true);
      await tester.tapAt(tester.getCenter(find.byType(TapToFocus)));
      await tester.pump(const Duration(milliseconds: 50));
      final scale = tester.widget<Transform>(
        find.descendant(
          of: find.byType(FocusRing),
          matching: find.byType(Transform),
        ),
      );
      expect(scale.transform.getMaxScaleOnAxis(), 1);
      expect(ringOpacity(tester), 1);
      await tester.pumpAndSettle();
      expect(ringOpacity(tester), 0);
    });
  });
}
