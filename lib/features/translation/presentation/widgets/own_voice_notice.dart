import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Tells the user, for as long as it lasts, that somebody in the call has
/// their voice translated by Google.
class OwnVoiceNotice extends StatelessWidget {
  const OwnVoiceNotice(this.isTranslated, {super.key});

  final ValueListenable<bool> isTranslated;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: isTranslated,
    builder: (context, translated, _) => !translated
        ? const SizedBox.shrink()
        : Semantics(
            liveRegion: true,
            child: Container(
              margin: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xE6000000),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: Colors.white38),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 8,
                children: [
                  const Icon(Icons.translate, color: Colors.white, size: 18),
                  Flexible(
                    child: Text(
                      'translation_consent.own_voice'.tr(),
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ),
                ],
              ),
            ),
          ),
  );
}
