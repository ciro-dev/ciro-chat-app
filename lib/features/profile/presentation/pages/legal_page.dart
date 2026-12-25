import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/app_constants.dart';
import '../../../../core/theme/app_typography.dart';

/// The two texts that people accept with their account. The same texts must be
/// on the website: change both together.
enum LegalText {
  terms('help_terms_service', 'terms', 9),
  privacy('help_privacy_policy', 'privacy', 9);

  const LegalText(this.titleKey, this.prefix, this.sections);

  final String titleKey;
  final String prefix;
  final int sections;
}

/// Shows a [LegalText]. Opens over any page, also before the login.
class LegalPage extends StatelessWidget {
  const LegalPage(this.text, {super.key});

  final LegalText text;

  static Future<void> open(BuildContext context, LegalText text) =>
      Navigator.of(
        context,
      ).push(MaterialPageRoute<void>(builder: (_) => LegalPage(text)));

  String _tr(String key) =>
      '${text.prefix}_$key'.tr(namedArgs: {'email': AppConstants.supportEmail});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surface,
      appBar: AppBar(
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        centerTitle: true,
        title: Text(text.titleKey.tr(), style: AppTypography.subtitle1),
      ),
      body: SafeArea(
        child: SelectionArea(
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              Text(_tr('last_updated'), style: AppTypography.caption),
              const SizedBox(height: 16),
              Text(_tr('intro'), style: AppTypography.body2),
              for (var i = 1; i <= text.sections; i++) ...[
                const SizedBox(height: 24),
                Text(
                  _tr('sec${i}_title'),
                  style: AppTypography.subtitle1.copyWith(fontSize: 16),
                ),
                const SizedBox(height: 8),
                Text(_tr('sec${i}_body'), style: AppTypography.body2),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The sentence at the login that says what the user accepts, with a link to
/// each text.
class AcceptTermsText extends StatefulWidget {
  const AcceptTermsText({super.key});

  @override
  State<AcceptTermsText> createState() => _AcceptTermsTextState();
}

class _AcceptTermsTextState extends State<AcceptTermsText> {
  late final _links = {
    for (final text in LegalText.values)
      '{${text.name}}': (
        text: text,
        tap: TapGestureRecognizer()
          ..onTap = () => LegalPage.open(context, text),
      ),
  };

  @override
  void dispose() {
    for (final link in _links.values) {
      link.tap.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sentence = 'auth_accept_terms'.tr();
    final spans = <InlineSpan>[];
    sentence.splitMapJoin(
      RegExp(r'\{\w+\}'),
      onMatch: (match) {
        final link = _links[match[0]]!;
        spans.add(
          TextSpan(
            text: link.text.titleKey.tr(),
            style: const TextStyle(
              color: AppColors.primaryDark,
              fontWeight: FontWeight.w600,
              decoration: TextDecoration.underline,
            ),
            recognizer: link.tap,
          ),
        );
        return '';
      },
      onNonMatch: (plain) {
        spans.add(TextSpan(text: plain));
        return '';
      },
    );
    return Text.rich(
      TextSpan(children: spans),
      textAlign: TextAlign.center,
      style: AppTypography.caption,
    );
  }
}
