import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

/// "Today", "Yesterday" or the date of [startedAt] (epoch milliseconds).
String callDayLabel(int startedAt) {
  final dt = DateTime.fromMillisecondsSinceEpoch(startedAt);
  final now = DateTime.now();
  if (DateUtils.isSameDay(dt, now)) return 'calls_today'.tr();
  final yesterday = now.subtract(const Duration(days: 1));
  if (DateUtils.isSameDay(dt, yesterday)) return 'calls_yesterday'.tr();
  return '${dt.month}/${dt.day}/${dt.year}';
}

/// The time of day of [startedAt] on a 12-hour clock.
String callTimeLabel(int startedAt, BuildContext context) {
  final dt = DateTime.fromMillisecondsSinceEpoch(startedAt);
  final hh = dt.hour % 12 == 0 ? 12 : dt.hour % 12;
  final mm = dt.minute.toString().padLeft(2, '0');
  final isArabic = context.locale.languageCode == 'ar';
  final ampm = dt.hour >= 12
      ? (isArabic ? 'م' : 'PM')
      : (isArabic ? 'ص' : 'AM');
  return '$hh:$mm $ampm';
}

/// `2:05`, or `1:02:05` from an hour up.
String callDurationLabel(int seconds) {
  String two(int n) => n.toString().padLeft(2, '0');
  final h = seconds ~/ 3600, m = seconds ~/ 60 % 60, s = two(seconds % 60);
  return h > 0 ? '$h:${two(m)}:$s' : '$m:$s';
}
