import 'dart:io';

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/theme/app_constants.dart';
import 'legal_page.dart';

class HelpFeedbackScreen extends StatefulWidget {
  const HelpFeedbackScreen({super.key});

  @override
  State<HelpFeedbackScreen> createState() => _HelpFeedbackScreenState();
}

class _HelpFeedbackScreenState extends State<HelpFeedbackScreen> {
  /// Such as "1.0.0 (219)". Empty until it is loaded.
  String _version = '';

  @override
  void initState() {
    super.initState();
    _loadVersion();
  }

  Future<void> _loadVersion() async {
    final info = await PackageInfo.fromPlatform();
    if (!mounted) return;
    setState(() => _version = '${info.version} (${info.buildNumber})');
  }

  /// Opens the email app with a new message to the support address. Without an
  /// email app the address is copied.
  Future<void> _writeEmail(String subject) async {
    final messenger = ScaffoldMessenger.of(context);
    final failed = 'help_mail_failed'.tr(
      namedArgs: {'email': AppConstants.supportEmail},
    );
    final system = Platform.isIOS ? 'iOS' : 'Android';
    // Not `queryParameters`: it writes spaces as "+", and email apps show it.
    final query = {
      'subject': 'Ciro: $subject',
      'body': '\n\n--\nCiro $_version, $system',
    }.entries.map((e) => '${e.key}=${Uri.encodeComponent(e.value)}').join('&');
    var opened = false;
    try {
      opened = await launchUrl(
        Uri(scheme: 'mailto', path: AppConstants.supportEmail, query: query),
      );
    } on PlatformException {
      // No email app.
    }
    if (opened) return;
    await Clipboard.setData(
      const ClipboardData(text: AppConstants.supportEmail),
    );
    messenger.showSnackBar(SnackBar(content: Text(failed)));
  }

  @override
  Widget build(BuildContext context) {
    final emails = [
      (
        icon: Icons.headset_mic_outlined,
        title: 'help_contact_us',
        subtitle: 'help_contact_us_desc',
        warning: false,
      ),
      (
        icon: Icons.warning_amber_rounded,
        title: 'help_report_problem',
        subtitle: 'help_report_problem_desc',
        warning: true,
      ),
      (
        icon: Icons.thumb_up_alt_outlined,
        title: 'help_send_feedback',
        subtitle: 'help_send_feedback_desc',
        warning: false,
      ),
    ];
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        title: Text(
          'profile_help_feedback'.tr(),
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            color: Colors.black,
            fontSize: 17,
          ),
        ),
        iconTheme: const IconThemeData(color: Colors.black),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => context.pop(),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.symmetric(horizontal: 20.0, vertical: 24.0),
        children: [
          for (final email in emails)
            _HelpCard(
              icon: email.icon,
              title: email.title.tr(),
              subtitle: email.subtitle.tr(),
              warning: email.warning,
              onTap: () => _writeEmail(email.title.tr()),
            ),
          _HelpCard(
            icon: Icons.privacy_tip_outlined,
            title: LegalText.privacy.titleKey.tr(),
            onTap: () => LegalPage.open(context, LegalText.privacy),
          ),
          _HelpCard(
            icon: Icons.description_outlined,
            title: LegalText.terms.titleKey.tr(),
            onTap: () => LegalPage.open(context, LegalText.terms),
          ),
          // The licences of the packages ask for this list, for example the
          // LGPL of ffmpeg.
          _HelpCard(
            icon: Icons.code,
            title: 'help_licenses'.tr(),
            onTap: () => showLicensePage(
              context: context,
              applicationName: 'Ciro',
              applicationVersion: _version,
            ),
          ),
          _HelpCard(
            icon: Icons.info_outline_rounded,
            title: 'help_app_info'.tr(),
            subtitle: 'help_version'.tr(namedArgs: {'version': _version}),
          ),
        ],
      ),
    );
  }
}

class _HelpCard extends StatelessWidget {
  const _HelpCard({
    required this.icon,
    required this.title,
    this.subtitle,
    this.warning = false,
    this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final bool warning;

  /// None for a card that only tells something.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final subtitle = this.subtitle;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: Colors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: Colors.grey.shade200),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 22,
                  backgroundColor: warning
                      ? const Color(0xFFFFF0F0)
                      : Colors.grey.shade100,
                  child: Icon(
                    icon,
                    color: warning ? const Color(0xFFE53935) : Colors.black54,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 15,
                          color: Colors.black87,
                        ),
                      ),
                      if (subtitle != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          subtitle,
                          style: TextStyle(
                            color: Colors.grey.shade600,
                            fontSize: 13,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (onTap != null)
                  Icon(
                    Icons.chevron_right,
                    color: Colors.grey.shade400,
                    size: 22,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
