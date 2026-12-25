import 'package:ciro_chat_app/features/reels/presentation/widgets/capture_duration_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../family_allowance/presentation/ui_test_helpers.dart';

void main() {
  setUpAll(initUiTests);

  testWidgets('the longest choice is 59 seconds', (tester) async {
    Duration? chosen;
    await pumpUi(
      tester,
      CaptureDurationSelector(
        cap: const Duration(seconds: 15),
        enabled: true,
        onCapSelected: (cap) => chosen = cap,
      ),
      locale: const Locale('en'),
      scaffold: true,
    );

    expect(find.text('60s'), findsNothing);
    await tester.tap(find.text('59s'));
    expect(chosen, const Duration(seconds: 59));
  });
}
