import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../payment/presentation/widgets/buy_minutes_link.dart';
import '../bloc/translation_cubit.dart';

/// [seconds] of translation as whole minutes, the unit they are sold in.
String translationMinutes(int seconds) {
  if (seconds > 0 && seconds < 60) return 'translation_minutes.less'.tr();
  final n = seconds ~/ 60;
  final form = switch (n) {
    1 => 'one',
    2 => 'two',
    // Arabic counts 3 to 10 with its own plural.
    _ when n % 100 >= 3 && n % 100 <= 10 => 'few',
    _ => 'other',
  };
  return 'translation_minutes.$form'.tr(namedArgs: {'n': '$n'});
}

const _deniedReasons = {
  'insufficient_credits',
  'not_a_participant',
  'unsupported_language',
  'unauthenticated',
  'voice_not_supported',
};

String _noticeText(TranslationSideEvent event) => switch (event) {
  TranslationSocketError() => 'translation_no_connection'.tr(),
  TranslationRefused(:final reason) =>
    'translation_denied_${_deniedReasons.contains(reason) ? reason : 'unknown'}'
        .tr(),
  TranslationInterrupted() => 'translation_unavailable_badge'.tr(),
  TranslationCreditsLow(:final remainingSeconds) =>
    'translation_credits_low'.tr(
      namedArgs: {'minutes': translationMinutes(remainingSeconds)},
    ),
  TranslationCreditsExhausted() => 'translation_credits_exhausted'.tr(),
};

bool _outOfMinutes(TranslationSideEvent event) =>
    event is TranslationCreditsExhausted ||
    event is TranslationRefused && event.reason == 'insufficient_credits';

/// Tells the listener why translation stopped or is about to, with a way to buy
/// minutes when they ran out.
void showTranslationNotice(BuildContext context, TranslationSideEvent event) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  final text = Text(_noticeText(event));
  messenger
    ?..hideCurrentSnackBar()
    ..showSnackBar(
      _outOfMinutes(event)
          ? SnackBar(
              duration: const Duration(seconds: 10),
              content: Row(
                children: [
                  Expanded(child: text),
                  BuyMinutesLink(
                    from: BuyMinutesFrom.call,
                    builder: (context, open) => TextButton(
                      onPressed: () {
                        messenger.hideCurrentSnackBar();
                        open();
                      },
                      child: Text('buy_minutes.link'.tr()),
                    ),
                  ),
                ],
              ),
            )
          : SnackBar(content: text),
    );
}
