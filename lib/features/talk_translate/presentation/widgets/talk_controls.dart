import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../translation/presentation/widgets/translation_page.dart';
import '../../domain/entities/talk_side.dart';
import '../bloc/talk_translate_cubit.dart';
import 'talk_colors.dart';
import 'talk_language_sheet.dart';
import 'talk_phrases.dart';

const _hint = TextStyle(
  fontSize: 15,
  height: 1.4,
  fontWeight: FontWeight.w600,
  color: TranslationPage.bodyText,
);

/// The two languages and the two buttons.
class TalkControls extends StatelessWidget {
  const TalkControls(this.state, {super.key});

  final TalkTranslateState state;

  @override
  Widget build(BuildContext context) {
    final holding = state.holding;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // The buttons stay where they are, under the finger, while the parts
        // above and below them change.
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 78),
          child: holding == null
              ? Row(
                  spacing: 16,
                  children: [
                    for (final side in TalkSide.values)
                      Expanded(child: _Language(side, state)),
                  ],
                )
              : Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: _Waveform(state, color: holding.accent),
                  ),
                ),
        ),
        Row(
          spacing: 16,
          children: [
            for (final side in TalkSide.values)
              Expanded(child: _HoldButton(side, state)),
          ],
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 28),
          child: holding != null
              ? _Phrase(
                  releasePhrase(holding, state.languageOf(holding)),
                  side: holding,
                  language: state.languageOf(holding),
                )
              : state.translating
              ? Text('talk_translate.translating'.tr(), style: _hint)
              : Row(
                  spacing: 16,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final side in TalkSide.values)
                      Expanded(
                        // The button says the same to a screen reader.
                        child: ExcludeSemantics(
                          child: _Phrase(
                            holdPhrase(side, state.languageOf(side)),
                            side: side,
                            language: state.languageOf(side),
                          ),
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

/// A text for the person who holds the button of [side].
class _Phrase extends StatelessWidget {
  const _Phrase(this.text, {required this.side, required this.language});

  final String text;
  final TalkSide side;
  final String language;

  @override
  Widget build(BuildContext context) => Text(
    text,
    textAlign: TextAlign.center,
    locale: side == TalkSide.me ? null : Locale(language),
    textDirection: side == TalkSide.me ? null : directionOf(language),
    style: _hint,
  );
}

class _Language extends StatelessWidget {
  const _Language(this.side, this.state);

  final TalkSide side;
  final TalkTranslateState state;

  @override
  Widget build(BuildContext context) => Column(
    spacing: 8,
    children: [
      Text(
        'talk_translate.${side.name}'.tr(),
        style: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w700,
          color: side.nameColor,
        ),
      ),
      Semantics(
        label: 'talk_translate.${side.name}_language'.tr(),
        child: OutlinedButton(
          onPressed: state.canSpeak
              ? () => showTalkLanguages(context, side)
              : null,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(46),
            padding: const EdgeInsets.symmetric(horizontal: 12),
            side: const BorderSide(color: Color(0xFFD5D9DC)),
            textStyle: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 16,
              fontWeight: FontWeight.w600,
              letterSpacing: 0,
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            spacing: 6,
            children: [
              Flexible(
                child: Text(
                  'language_names.${state.languageOf(side)}'.tr(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 20,
                color: Color(0xFF616161),
              ),
            ],
          ),
        ),
      ),
    ],
  );
}

/// Records while a finger is on it.
class _HoldButton extends StatefulWidget {
  const _HoldButton(this.side, this.state);

  final TalkSide side;
  final TalkTranslateState state;

  @override
  State<_HoldButton> createState() => _HoldButtonState();
}

class _HoldButtonState extends State<_HoldButton> {
  /// The finger on this button. Others do not count.
  int? _finger;

  void _press() => context.read<TalkTranslateCubit>().press(
    widget.side,
    region: View.of(context).platformDispatcher.locale.countryCode,
  );

  void _release() => context.read<TalkTranslateCubit>().release(widget.side);

  void _up(PointerEvent event) {
    if (event.pointer != _finger) return;
    _finger = null;
    _release();
  }

  @override
  Widget build(BuildContext context) {
    final side = widget.side, state = widget.state;
    final held = state.holding == side;
    final off = !held && !state.canSpeak;
    final language = state.languageOf(side);
    return Semantics(
      button: true,
      enabled: !off,
      label:
          '${held ? releasePhrase(side, language) : holdPhrase(side, language)}, '
          '${'language_names.$language'.tr()}',
      // A screen reader can't hold a button, so there one tap starts it and
      // the next one ends it.
      onTap: off ? null : (held ? _release : _press),
      child: Listener(
        onPointerDown: (event) {
          if (_finger != null || off) return;
          _finger = event.pointer;
          _press();
        },
        onPointerUp: _up,
        onPointerCancel: _up,
        child: SizedBox(
          height: 122,
          child: Center(
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              width: held ? 104 : 88,
              height: held ? 104 : 88,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: held
                    ? side.held
                    : off
                    ? const Color(0xFFE4E8EB)
                    : side.accent,
                boxShadow: [
                  if (held) BoxShadow(color: side.ring, spreadRadius: 9),
                ],
              ),
              child: Icon(
                Icons.mic_none_rounded,
                size: held ? 46 : 40,
                color: off ? const Color(0xFFA3ABB0) : Colors.white,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// How loud the speech is, and for how long it has been going.
class _Waveform extends StatelessWidget {
  const _Waveform(this.state, {required this.color});

  final TalkTranslateState state;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final levels = state.levels;
    final empty = TalkTranslateState.levelCount - levels.length;
    final seconds = state.recorded.inSeconds;
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      textDirection: TextDirection.ltr,
      spacing: 16,
      children: [
        ExcludeSemantics(
          child: SizedBox(
            height: 50,
            child: Row(
              textDirection: TextDirection.ltr,
              spacing: 5,
              children: [
                for (var i = 0; i < TalkTranslateState.levelCount; i++)
                  AnimatedContainer(
                    duration: const Duration(milliseconds: 100),
                    width: 6,
                    height: 8 + 40 * (i < empty ? 0 : levels[i - empty]),
                    decoration: BoxDecoration(
                      color: color,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
              ],
            ),
          ),
        ),
        Text(
          '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}',
          textDirection: TextDirection.ltr,
          style: const TextStyle(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}
