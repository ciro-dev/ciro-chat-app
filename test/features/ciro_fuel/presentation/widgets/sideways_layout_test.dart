import 'package:ciro_chat_app/features/ciro_fuel/domain/services/guide_box.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/guide_box_overlay.dart';
import 'package:ciro_chat_app/features/ciro_fuel/presentation/widgets/sideways_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// R53: the dashboard steps held on the side.
void main() {
  const phone = Size(390, 844);

  Future<void> pumpOnPhone(
    WidgetTester tester,
    Widget child, {
    EdgeInsets padding = EdgeInsets.zero,
  }) async {
    tester.view.physicalSize = phone;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(size: phone, padding: padding),
        child: Directionality(textDirection: TextDirection.ltr, child: child),
      ),
    );
  }

  test('the safe area turns with the layout: the notch is on the left', () {
    expect(
      SidewaysLayout.turn(const EdgeInsets.fromLTRB(1, 2, 3, 4)),
      const EdgeInsets.fromLTRB(2, 3, 4, 1),
    );
  });

  testWidgets('the child gets the landscape size and the turned insets', (
    tester,
  ) async {
    late MediaQueryData inner;
    late Size laidOut;
    await pumpOnPhone(
      tester,
      SidewaysLayout(
        child: LayoutBuilder(
          builder: (context, constraints) {
            inner = MediaQuery.of(context);
            laidOut = constraints.biggest;
            return const SizedBox.expand();
          },
        ),
      ),
      padding: const EdgeInsets.only(top: 47, bottom: 34),
    );
    expect(laidOut, phone.flipped);
    expect(inner.size, phone.flipped);
    expect(inner.padding, const EdgeInsets.only(left: 47, right: 34));
  });

  testWidgets('a box drawn on the turned layout covers its portrait box', (
    tester,
  ) async {
    const box = GuideBox.dashboardSideways;
    const key = ValueKey('box');
    await pumpOnPhone(
      tester,
      SidewaysLayout(
        child: Stack(
          children: [
            Positioned.fromRect(
              rect: box.toRect(phone.flipped),
              child: const SizedBox.expand(key: key),
            ),
          ],
        ),
      ),
    );
    final drawn = tester.getRect(find.byKey(key));
    final portrait = box.onPortraitPreview.toRect(phone);
    expect(drawn.left, closeTo(portrait.left, 0.01));
    expect(drawn.top, closeTo(portrait.top, 0.01));
    expect(drawn.width, closeTo(portrait.width, 0.01));
    expect(drawn.height, closeTo(portrait.height, 0.01));
    expect(
      box.onPortraitPreview,
      const GuideBox(
        widthFraction: 0.5,
        heightFraction: 0.66,
        centerX: 0.5,
        centerY: 0.45,
      ),
    );
  });

  group('the cluster outline', () {
    Finder outline() => find.byWidgetPredicate(
      (w) => w is CustomPaint && w.foregroundPainter is ClusterOutlinePainter,
    );

    testWidgets('only with cluster: true', (tester) async {
      await pumpOnPhone(
        tester,
        const GuideBoxOverlay(box: GuideBox.dashboardSideways),
      );
      expect(outline(), findsNothing);
      await pumpOnPhone(
        tester,
        const GuideBoxOverlay(box: GuideBox.dashboardSideways, cluster: true),
      );
      expect(outline(), findsOneWidget);
    });

    testWidgets('a housing, two dials with nine ticks each and a display', (
      tester,
    ) async {
      const box = GuideBox(widthFraction: 0.8, heightFraction: 0.4);
      await pumpOnPhone(
        tester,
        SizedBox.fromSize(
          size: const Size(400, 200),
          child: CustomPaint(
            foregroundPainter: ClusterOutlinePainter(box: box),
          ),
        ),
      );
      PaintPattern ticks(PaintPattern p) {
        for (var i = 0; i < 9; i++) {
          p.line();
        }
        return p;
      }

      expect(
        outline(),
        ticks(
          ticks(
            paints
              ..rrect()
              ..arc(),
          )..arc(),
        )..rrect(),
      );
    });

    test('repaints only for another box', () {
      final a = ClusterOutlinePainter(box: GuideBox.dashboardSideways);
      expect(
        a.shouldRepaint(ClusterOutlinePainter(box: GuideBox.dashboardSideways)),
        isFalse,
      );
      expect(
        a.shouldRepaint(ClusterOutlinePainter(box: GuideBox.dashboard)),
        isTrue,
      );
    });
  });
}
