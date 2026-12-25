import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:easy_localization/easy_localization.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/routing/app_router.dart';
import '../../../chat/presentation/bloc/chat_cubit.dart';
import '../../../contacts/data/contacts_service.dart';
import '../../../moderation/presentation/pages/blocked_people_page.dart';
import '../../../translation/data/services/translation_consent.dart';
import '../../../translation/presentation/widgets/translation_consent_dialog.dart';
import '../../domain/entities/privacy_settings.dart';
import '../bloc/privacy_cubit.dart';
import '../widgets/profile_failure_text.dart';

class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  static String _titleKey(PrivacyField field) => switch (field) {
    PrivacyField.lastSeen => 'privacy_last_seen',
    PrivacyField.profilePhoto => 'privacy_profile_photo',
    PrivacyField.about => 'privacy_about',
    PrivacyField.status => 'privacy_status',
  };

  static String _audienceKey(PrivacyAudience audience) => switch (audience) {
    PrivacyAudience.everyone => 'privacy_everyone',
    PrivacyAudience.contacts => 'privacy_my_contacts',
    PrivacyAudience.nobody => 'privacy_no_one',
  };

  Future<void> _change(
    BuildContext context,
    PrivacyField field,
    PrivacyAudience current,
  ) async {
    final cubit = context.read<PrivacyCubit>();
    final value = await _pickAudience(context, _titleKey(field).tr(), current);
    if (value == null) return;
    final failure = await cubit.change(field, value);
    if (failure == null || !context.mounted) return;
    showProfileMessage(context, profileFailureText(failure));
  }

  Future<PrivacyAudience?> _pickAudience(
    BuildContext context,
    String title,
    PrivacyAudience current,
  ) {
    return showDialog<PrivacyAudience>(
      context: context,
      builder: (context) {
        return Dialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          backgroundColor: Colors.white,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              vertical: 24.0,
              horizontal: 16.0,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: Colors.black87,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                for (final audience in PrivacyAudience.values) ...[
                  if (audience != PrivacyAudience.values.first)
                    const Divider(height: 1, color: Color(0xFFEEEEEE)),
                  _buildPopupOption(
                    context,
                    audience,
                    isSelected: audience == current,
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildPopupOption(
    BuildContext context,
    PrivacyAudience audience, {
    required bool isSelected,
  }) {
    return InkWell(
      onTap: () => Navigator.of(context).pop(audience),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16.0, horizontal: 8.0),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              _audienceKey(audience).tr(),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w500,
                color: Colors.black87,
              ),
            ),
            if (isSelected)
              const Icon(Icons.check_circle, color: Color(0xFF4CA440), size: 24)
            else
              const Icon(Icons.circle_outlined, color: Colors.grey, size: 24),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        title: Text(
          'privacy_main_title'.tr(),
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            color: Colors.black,
            fontSize: 17,
          ),
        ),
        iconTheme: const IconThemeData(color: Colors.black),
        leading: IconButton(
          icon: Icon(
            context.locale.languageCode == 'ar'
                ? Icons.arrow_forward
                : Icons.arrow_back,
          ),
          onPressed: () => context.pop(),
        ),
      ),
      body: BlocBuilder<PrivacyCubit, PrivacyState>(
        builder: (context, state) {
          final settings = state.settings;
          if (settings == null) {
            final failure = state.failure;
            return failure == null
                ? const ProfileLoading()
                : ProfileLoadError(
                    failure: failure,
                    onRetry: context.read<PrivacyCubit>().load,
                  );
          }
          return ListView(
            padding: const EdgeInsets.symmetric(
              horizontal: 16.0,
              vertical: 16.0,
            ),
            children: [
              for (final field in PrivacyField.values)
                _buildPrivacyOption(
                  _titleKey(field).tr(),
                  _audienceKey(settings.of(field)).tr(),
                  () => _change(context, field, settings.of(field)),
                ),
              const SizedBox(height: 16),
              Text(
                'privacy_change_desc'.tr(),
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 13, color: Colors.grey),
              ),
              const SizedBox(height: 24),
              const _ContactsSwitch(),
              const SizedBox(height: 12),
              const _TranslationSwitch(),
              const SizedBox(height: 24),
              _buildPrivacyOption(
                'moderation.blocked_people'.tr(),
                '',
                () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => const BlockedPeoplePage(),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildPrivacyOption(String title, String value, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: Material(
        color: Colors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: Colors.grey.withOpacity(0.15)),
        ),
        child: ListTile(
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 4,
          ),
          title: Text(
            title,
            style: const TextStyle(
              fontWeight: FontWeight.w500,
              fontSize: 15,
              color: Colors.black87,
            ),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                value,
                style: const TextStyle(color: Colors.grey, fontSize: 14),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.chevron_right, color: Colors.black54, size: 24),
            ],
          ),
          onTap: onTap,
        ),
      ),
    );
  }
}

/// Whether the phone's contacts go to the server. Off also deletes them there.
class _ContactsSwitch extends StatefulWidget {
  const _ContactsSwitch();

  @override
  State<_ContactsSwitch> createState() => _ContactsSwitchState();
}

class _ContactsSwitchState extends State<_ContactsSwitch> {
  /// Null while it is read or changed.
  bool? _on;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    final on = await getIt<ContactsService>().isAllowed();
    if (mounted) setState(() => _on = on);
  }

  Future<void> _change(bool on) async {
    setState(() => _on = null);
    if (on) {
      await context.push(AppRouterName.contactsAccess);
    } else if (!await context.read<ChatCubit>().forgetContacts() && mounted) {
      showProfileMessage(context, 'contacts.sync_off_failed'.tr());
    }
    await _read();
  }

  @override
  Widget build(BuildContext context) => _PrivacySwitch(
    title: 'contacts.sync'.tr(),
    note: 'contacts.sync_note'.tr(),
    value: _on ?? false,
    onChanged: _on == null ? null : _change,
  );
}

/// Whether voices may go to Google for a translation. Off also stops a
/// translation that is running.
class _TranslationSwitch extends StatefulWidget {
  const _TranslationSwitch();

  @override
  State<_TranslationSwitch> createState() => _TranslationSwitchState();
}

class _TranslationSwitchState extends State<_TranslationSwitch> {
  final _consent = getIt<TranslationConsent>();

  @override
  void initState() {
    super.initState();
    _consent.load();
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: _consent.given,
    builder: (context, given, _) => _PrivacySwitch(
      title: 'translation_consent.allow_switch'.tr(),
      note: 'translation_consent.allow_switch_note'.tr(),
      value: given,
      onChanged: (on) =>
          on ? askTranslationConsent(context) : _consent.takeBack(),
    ),
  );
}

class _PrivacySwitch extends StatelessWidget {
  const _PrivacySwitch({
    required this.title,
    required this.note,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String note;
  final bool value;
  final ValueChanged<bool>? onChanged;

  @override
  Widget build(BuildContext context) => Material(
    color: Colors.white,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
      side: BorderSide(color: Colors.grey.withAlpha(38)),
    ),
    child: SwitchListTile(
      value: value,
      onChanged: onChanged,
      activeThumbColor: const Color(0xFF4CA440),
      title: Text(
        title,
        style: const TextStyle(
          fontWeight: FontWeight.w500,
          fontSize: 15,
          color: Colors.black87,
        ),
      ),
      subtitle: Text(
        note,
        style: const TextStyle(fontSize: 13, color: Colors.grey),
      ),
    ),
  );
}
