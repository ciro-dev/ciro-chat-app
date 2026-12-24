import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../translation/domain/entities/supported_languages.dart';
import '../../../translation/presentation/widgets/translation_page.dart';
import '../../domain/entities/talk_side.dart';
import '../bloc/talk_translate_cubit.dart';

/// Picks the language of [side].
Future<void> showTalkLanguages(BuildContext context, TalkSide side) async {
  final cubit = context.read<TalkTranslateCubit>();
  final picked = await showModalBottomSheet<String>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    backgroundColor: AppColors.surface,
    builder: (context) => TranslationPage.themed(
      _Languages(side: side, current: cubit.state.languageOf(side)),
    ),
  );
  if (picked != null && !cubit.isClosed) cubit.pickLanguage(side, picked);
}

class _Languages extends StatelessWidget {
  const _Languages({required this.side, required this.current});

  final TalkSide side;
  final String current;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * 0.7,
    ),
    child: Material(
      color: Colors.transparent,
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(
              'talk_translate.${side.name}_language'.tr(),
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
          ),
          for (final code in kSupportedTranslationLanguages)
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              title: Text('language_names.$code'.tr()),
              // The other person looks for their language in its own name.
              subtitle: Text(
                kTranslationLanguageNames[code]!,
                locale: Locale(code),
              ),
              selected: code == current,
              trailing: code == current
                  ? const Icon(
                      Icons.check_rounded,
                      color: AppColors.primaryDark,
                    )
                  : null,
              onTap: () => Navigator.pop(context, code),
            ),
        ],
      ),
    ),
  );
}
