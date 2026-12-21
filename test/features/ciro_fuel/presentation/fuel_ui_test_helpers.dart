import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

export '../../family_allowance/presentation/ui_test_helpers.dart'
    show
        initUiTests,
        kLocales,
        pumpUi,
        stub,
        tr,
        expectNoOverflow,
        expectDirection;

/// A raw `fuel.` key on screen means a missing string.
void expectNoRawFuelKeys(WidgetTester tester) {
  final raw = find.byWidgetPredicate(
    (w) => w is Text && (w.data ?? '').startsWith('fuel.'),
  );
  expect(
    raw,
    findsNothing,
    reason: 'untranslated: ${tester.widgetList<Text>(raw).map((t) => t.data)}',
  );
}

/// Scrolls the page's main list until [finder] is built and on screen, then
/// lays out a frame so a tap lands on it. `ensureVisible` alone jumps without
/// a frame, and a lazy list does not build what is far below the fold (the
/// home page at 200 % text).
Future<void> reveal(WidgetTester tester, Finder finder) async {
  await tester.scrollUntilVisible(
    finder,
    200,
    scrollable: find.byType(Scrollable).first,
  );
  await tester.pump();
}

/// No text field of any kind: the driver never types a reading.
void expectNoTextInput(WidgetTester tester) {
  expect(find.byType(TextField), findsNothing);
  expect(find.byType(TextFormField), findsNothing);
  expect(find.byType(EditableText), findsNothing);
}

/// An `SvgPicture.asset` of [asset] (a `FuelAssets` path).
Finder findSvg(String asset) => find.byWidgetPredicate(
  (w) =>
      w is SvgPicture &&
      w.bytesLoader is SvgAssetLoader &&
      (w.bytesLoader as SvgAssetLoader).assetName == asset,
  description: 'SvgPicture.asset($asset)',
);
