import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../translation/presentation/widgets/translation_page.dart';
import '../../domain/entities/talk_side.dart';
import '../bloc/talk_translate_state.dart';
import 'talk_colors.dart';
import 'talk_phrases.dart';

/// What one person said, its translation, and a button to hear it again.
class TalkBubble extends StatelessWidget {
  const TalkBubble(
    this.turn, {
    super.key,
    required this.playing,
    required this.onReplay,
  });

  final TalkTurn turn;
  final bool playing;

  /// `null` while the button can't be used.
  final VoidCallback? onReplay;

  @override
  Widget build(BuildContext context) {
    final side = turn.side;
    final mine = side == TalkSide.me;
    const round = Radius.circular(24), corner = Radius.circular(6);
    return Align(
      alignment: mine
          ? AlignmentDirectional.centerStart
          : AlignmentDirectional.centerEnd,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 318),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
          decoration: BoxDecoration(
            color: side.bubble,
            borderRadius: BorderRadiusDirectional.only(
              topStart: round,
              topEnd: round,
              bottomStart: mine ? corner : round,
              bottomEnd: mine ? round : corner,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              Text.rich(
                TextSpan(
                  text: 'talk_translate.${side.name}'.tr(),
                  children: [
                    if (turn.model != null)
                      TextSpan(
                        text: '  ${turn.model}',
                        style: const TextStyle(fontWeight: FontWeight.w500),
                      ),
                  ],
                ),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: side.nameColor,
                ),
              ),
              if (turn.source.isNotEmpty)
                _Speech(
                  turn.source,
                  language: turn.sourceLanguage,
                  style: const TextStyle(
                    fontSize: 15,
                    height: 1.55,
                    fontWeight: FontWeight.w500,
                    color: TranslationPage.bodyText,
                  ),
                ),
              if (turn.translation.isNotEmpty || turn.canReplay)
                Row(
                  spacing: 10,
                  children: [
                    Expanded(
                      child: _Speech(
                        turn.translation,
                        language: turn.targetLanguage,
                        style: const TextStyle(
                          fontSize: 22,
                          height: 1.45,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    if (turn.canReplay)
                      IconButton(
                        onPressed: onReplay,
                        tooltip:
                            (playing
                                    ? 'talk_translate.stop_replay'
                                    : 'talk_translate.replay')
                                .tr(),
                        iconSize: 22,
                        style: IconButton.styleFrom(
                          fixedSize: const Size.square(44),
                          backgroundColor: Colors.white,
                          foregroundColor: side.accent,
                          disabledBackgroundColor: Colors.white,
                          disabledForegroundColor: const Color(0xFFA3ABB0),
                        ),
                        icon: Icon(
                          playing
                              ? Icons.stop_rounded
                              : Icons.volume_up_outlined,
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A text in [language], which is not always the app's.
class _Speech extends StatelessWidget {
  const _Speech(this.text, {required this.language, required this.style});

  final String text;
  final String language;
  final TextStyle style;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: double.infinity,
    child: Text(
      text,
      // Picks the right shapes of the characters Chinese and Japanese share.
      locale: Locale(language),
      textDirection: directionOf(language),
      style: style,
    ),
  );
}
