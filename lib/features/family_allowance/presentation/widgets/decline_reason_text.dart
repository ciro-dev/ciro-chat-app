import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../domain/entities/activity_item.dart';

/// Localized text for a decline reason (`allowance.declineReasons.*`).
String declineReasonText(DeclineReason reason) =>
    'allowance.declineReasons.${reason.wireName}'.tr();

class DeclineReasonText extends StatelessWidget {
  final DeclineReason reason;
  final TextStyle? style;

  const DeclineReasonText(this.reason, {super.key, this.style});

  @override
  Widget build(BuildContext context) =>
      Text(declineReasonText(reason), style: style);
}
