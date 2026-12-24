import 'package:ciro_chat_app/features/call_history/domain/entities/call_history_record.dart';
import 'package:ciro_chat_app/features/call_history/presentation/pages/call_information_screen.dart';
import 'package:ciro_chat_app/features/call_history/presentation/widgets/call_time.dart';
import 'package:flutter/material.dart';
import 'package:flutter_screenutil/flutter_screenutil.dart';
import 'package:flutter_test/flutter_test.dart';

import '../family_allowance/presentation/ui_test_helpers.dart';

/// The screen shows the call that was tapped, never sample details.
void main() {
  setUpAll(initUiTests);

  Future<void> pump(
    WidgetTester tester, {
    required DateTime startedAt,
    CallDirection direction = CallDirection.outgoing,
    CallOutcome outcome = CallOutcome.answered,
    CallType callType = CallType.voice,
    int durationSeconds = 0,
    Locale locale = const Locale('en'),
  }) => pumpUi(
    tester,
    ScreenUtilInit(
      designSize: const Size(390, 844),
      builder: (_, __) => CallInformationScreen(
        record: CallHistoryRecord(
          id: 'c1',
          contactUserId: 'real-user',
          contactName: 'Sara Ali',
          direction: direction,
          outcome: outcome,
          callType: callType,
          startedAt: startedAt.millisecondsSinceEpoch,
          durationSeconds: durationSeconds,
        ),
      ),
    ),
    locale: locale,
  );

  final now = DateTime.now();
  DateTime daysAgo(int days, int hour, int minute) =>
      DateTime(now.year, now.month, now.day - days, hour, minute);

  for (final locale in kLocales) {
    final arabic = locale.languageCode == 'ar';

    testWidgets(
      'an answered outgoing video call today (${locale.languageCode})',
      (tester) async {
        await pump(
          tester,
          startedAt: daysAgo(0, 14, 7),
          callType: CallType.video,
          durationSeconds: 125,
          locale: locale,
        );
        expect(find.text('Sara Ali'), findsOneWidget);
        expect(find.text(tr(locale, 'calls_today')), findsOneWidget);
        expect(find.text(tr(locale, 'calls_info_outgoing')), findsOneWidget);
        expect(find.text(tr(locale, 'calls_info_answered')), findsOneWidget);
        expect(find.text('2:07 ${arabic ? 'م' : 'PM'} · 2:05'), findsOneWidget);
        expect(find.byIcon(Icons.videocam), findsOneWidget);
        expectNoOverflow(tester);
        expectDirection(tester, locale);
      },
    );

    testWidgets('a missed incoming call yesterday (${locale.languageCode})', (
      tester,
    ) async {
      await pump(
        tester,
        startedAt: daysAgo(1, 0, 30),
        direction: CallDirection.incoming,
        outcome: CallOutcome.missed,
        locale: locale,
      );
      expect(find.text(tr(locale, 'calls_yesterday')), findsOneWidget);
      expect(find.text(tr(locale, 'calls_info_incoming')), findsOneWidget);
      expect(find.text(tr(locale, 'calls_info_not_answer')), findsOneWidget);
      expect(find.text('12:30 ${arabic ? 'ص' : 'AM'}'), findsOneWidget);
      expect(find.byIcon(Icons.call), findsOneWidget);
      expectNoOverflow(tester);
    });

    testWidgets('a declined call on an older day (${locale.languageCode})', (
      tester,
    ) async {
      await pump(
        tester,
        startedAt: DateTime(2025, 3, 9, 9, 5),
        outcome: CallOutcome.declined,
        locale: locale,
      );
      expect(find.text('3/9/2025'), findsOneWidget);
      expect(find.text(tr(locale, 'calls_info_declined')), findsOneWidget);
      expect(find.text(tr(locale, 'calls_today')), findsNothing);
      expectNoOverflow(tester);
    });
  }

  test('durations', () {
    expect(callDurationLabel(9), '0:09');
    expect(callDurationLabel(125), '2:05');
    expect(callDurationLabel(3725), '1:02:05');
  });
}
