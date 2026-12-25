import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import 'package:ciro_chat_app/core/di/injection.dart';
import 'package:ciro_chat_app/core/theme/app_colors.dart';
import 'package:ciro_chat_app/core/theme/app_typography.dart';
import 'package:ciro_chat_app/features/chat/presentation/bloc/chat_cubit.dart';
import 'package:ciro_chat_app/features/contacts/data/contacts_service.dart';

/// Says what happens with the phone's contacts, then asks for them.
class ContactsAccessView extends StatefulWidget {
  const ContactsAccessView({super.key, required this.onAnswer, this.onSkip});

  final ValueChanged<ContactsAnswer> onAnswer;

  /// Goes on without asking.
  final VoidCallback? onSkip;

  @override
  State<ContactsAccessView> createState() => _ContactsAccessViewState();
}

class _ContactsAccessViewState extends State<ContactsAccessView> {
  bool _asking = false;

  Future<void> _continue() async {
    setState(() => _asking = true);
    final answer = await getIt<ContactsService>().allow();
    if (!mounted) return;
    setState(() => _asking = false);
    if (answer == ContactsAnswer.allowed) {
      context.read<ChatCubit>().silentSyncContacts().ignore();
    }
    widget.onAnswer(answer);
  }

  @override
  Widget build(BuildContext context) {
    // Apple wants one way on from here, to the question of the phone itself.
    final canSkip =
        widget.onSkip != null && defaultTargetPlatform != TargetPlatform.iOS;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Icon(
              Icons.perm_contact_calendar_outlined,
              size: 72,
              color: AppColors.primary,
            ),
            const SizedBox(height: 24),
            Text(
              'contacts.title'.tr(),
              textAlign: TextAlign.center,
              style: AppTypography.headline3,
            ),
            for (final key in ['upload', 'effect', 'off']) ...[
              const SizedBox(height: 16),
              Text(
                'contacts.$key'.tr(),
                textAlign: TextAlign.center,
                style: AppTypography.body2,
              ),
            ],
            const SizedBox(height: 32),
            ElevatedButton(
              onPressed: _asking ? null : _continue,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(52),
              ),
              child: Text('contacts.continue'.tr()),
            ),
            if (canSkip)
              TextButton(
                onPressed: _asking ? null : widget.onSkip,
                child: Text(
                  'contacts.not_now'.tr(),
                  style: const TextStyle(color: AppColors.textSecondary),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
