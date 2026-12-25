import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/theme/app_colors.dart';
import '../../data/services/translation_consent.dart';
import 'translation_page.dart';

/// Whether voices may go to Google. Asks the user unless they allowed it
/// before. Going back without an answer is a no.
Future<bool> askTranslationConsent(BuildContext context) async {
  final consent = getIt<TranslationConsent>();
  if (await consent.load()) return true;
  if (!context.mounted) return false;
  final allowed = await showDialog<bool>(
    context: context,
    // Two people hold the phone on the talk page, and the second finger must
    // not close the question of the first.
    barrierDismissible: false,
    builder: (_) => const _ConsentDialog(),
  );
  if (allowed != true) return false;
  await consent.allow();
  return consent.given.value;
}

class _ConsentDialog extends StatelessWidget {
  const _ConsentDialog();

  @override
  Widget build(BuildContext context) => TranslationPage.themed(
    Dialog(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Text(
              'translation_consent.title'.tr(),
              style: const TextStyle(
                fontSize: 20,
                fontWeight: FontWeight.w800,
                color: AppColors.textPrimary,
              ),
            ),
            Text(
              'translation_consent.body'.tr(),
              style: const TextStyle(
                fontSize: 16,
                height: 1.6,
                color: TranslationPage.bodyText,
              ),
            ),
            const SizedBox(height: 4),
            // Both look the same, so that neither answer is pushed.
            for (final allow in const [true, false])
              FilledButton(
                onPressed: () => Navigator.pop(context, allow),
                child: Text(
                  'translation_consent.${allow ? 'allow' : 'refuse'}'.tr(),
                  textAlign: TextAlign.center,
                ),
              ),
          ],
        ),
      ),
    ),
  );
}
