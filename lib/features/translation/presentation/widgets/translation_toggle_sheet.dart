import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../payment/presentation/widgets/buy_minutes_link.dart';
import '../../domain/entities/supported_languages.dart';
import '../../domain/entities/translation_subscription.dart';
import '../bloc/translation_cubit.dart';
import '../bloc/translation_state.dart';
import 'translation_consent_dialog.dart';
import 'translation_notice.dart';

/// Modal bottom sheet with a CC on/off toggle, a target-language picker (T025)
/// and the minutes left. Apply turns translation of [speakerId] on or off, or
/// changes its language, on [cubit].
class TranslationToggleSheet extends StatefulWidget {
  final TranslationCubit cubit;
  final String speakerId;

  /// Group calls charge each translated person separately, so the sheet says so.
  final bool isGroupCall;

  const TranslationToggleSheet({
    super.key,
    required this.cubit,
    required this.speakerId,
    this.isGroupCall = false,
  });

  static Future<void> show(
    BuildContext context, {
    required TranslationCubit cubit,
    required String speakerId,
    bool isGroupCall = false,
  }) {
    cubit.refreshBalance();
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (_) => TranslationToggleSheet(
        cubit: cubit,
        speakerId: speakerId,
        isGroupCall: isGroupCall,
      ),
    );
  }

  @override
  State<TranslationToggleSheet> createState() => _TranslationToggleSheetState();
}

class _TranslationToggleSheetState extends State<TranslationToggleSheet> {
  late bool _enabled = _current?.isOn ?? false;
  String? _picked;
  late TranslationMode _mode = _current?.mode ?? TranslationMode.captions;

  // The app's language, unless this speaker already has another one.
  String get _language =>
      _picked ??
      widget.cubit.resolveTargetLanguage(
        widget.speakerId,
        deviceLanguageCode: context.locale.languageCode,
        supportedLanguages: kSupportedTranslationLanguages,
      );

  TranslationSubscription? get _current =>
      widget.cubit.state.subscriptions[widget.speakerId];

  /// On needs the consent. A refusal leaves the switch off.
  Future<void> _switch(bool on) async {
    if (on && !await askTranslationConsent(context)) return;
    if (mounted) setState(() => _enabled = on);
  }

  void _apply() {
    final cubit = widget.cubit;
    final speakerId = widget.speakerId;
    final current = _current;
    final isOn = current?.isOn ?? false;
    if (!_enabled) {
      if (isOn) cubit.unsubscribe(speakerId);
    } else if (!isOn || current?.status == TranslationStatus.unavailable) {
      cubit.subscribe(
        speakerId: speakerId,
        targetLanguage: _language,
        mode: _mode,
      );
    } else if (current?.targetLanguage != _language || current?.mode != _mode) {
      cubit.changeLanguage(
        speakerId: speakerId,
        targetLanguage: _language,
        mode: _mode,
      );
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.textHint,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'translation_toggle_title'.tr(),
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w600),
              textAlign: TextAlign.center,
            ),
            _MinutesLeft(widget.cubit),
            if (_current?.model case final model?)
              Text(
                model,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.textSecondary,
                ),
              ),
            BuyMinutesLink(
              from: BuyMinutesFrom.call,
              builder: (context, open) => TextButton(
                onPressed: () {
                  Navigator.of(context).pop();
                  open();
                },
                child: Text('buy_minutes.link'.tr()),
              ),
            ),
            if (widget.isGroupCall)
              Text(
                'translation_group_each_counted'.tr(),
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: Text('translation_toggle_enable'.tr()),
              value: _enabled,
              onChanged: _switch,
            ),
            if (_enabled) ...[
              // The server translates to a voice in 1:1 calls only.
              if (!widget.isGroupCall) ...[
                SegmentedButton<TranslationMode>(
                  segments: [
                    ButtonSegment(
                      value: TranslationMode.captions,
                      icon: const Icon(Icons.closed_caption_outlined),
                      label: Text('translation_mode_text'.tr()),
                    ),
                    ButtonSegment(
                      value: TranslationMode.voice,
                      icon: const Icon(Icons.record_voice_over_outlined),
                      label: Text('translation_mode_voice'.tr()),
                    ),
                  ],
                  selected: {_mode},
                  showSelectedIcon: false,
                  onSelectionChanged: (picked) =>
                      setState(() => _mode = picked.single),
                ),
                if (_mode == TranslationMode.voice)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      'translation_mode_voice_note'.tr(),
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: AppColors.textSecondary),
                    ),
                  ),
              ],
              const SizedBox(height: 8),
              Text(
                'translation_language_picker_title'.tr(),
                style: Theme.of(context).textTheme.titleMedium,
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 280),
                child: RadioGroup<String>(
                  groupValue: _language,
                  onChanged: (value) => setState(() => _picked = value),
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      for (final code in kSupportedTranslationLanguages)
                        RadioListTile<String>(
                          contentPadding: EdgeInsets.zero,
                          title: Text(kTranslationLanguageNames[code] ?? code),
                          value: code,
                        ),
                    ],
                  ),
                ),
              ),
            ],
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _apply,
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primary,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: Text('translation_apply'.tr()),
            ),
          ],
        ),
      ),
    );
  }
}

class _MinutesLeft extends StatelessWidget {
  const _MinutesLeft(this.cubit);

  final TranslationCubit cubit;

  @override
  Widget build(BuildContext context) =>
      BlocSelector<TranslationCubit, TranslationState, int?>(
        bloc: cubit,
        selector: (state) => state.remainingSeconds,
        builder: (context, seconds) => Padding(
          padding: const EdgeInsets.only(top: 4),
          child: Text(
            // Keeps its line while the balance loads, so nothing jumps.
            seconds == null
                ? ''
                : 'translation_minutes_left'.tr(
                    namedArgs: {'minutes': translationMinutes(seconds)},
                  ),
            key: const ValueKey('translation-minutes-left'),
            textAlign: TextAlign.center,
            style: const TextStyle(fontWeight: FontWeight.w600),
          ),
        ),
      );
}
