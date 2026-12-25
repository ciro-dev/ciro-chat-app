import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import 'package:ciro_chat_app/core/routing/app_router.dart';
import 'package:ciro_chat_app/core/theme/app_colors.dart';
import 'package:ciro_chat_app/features/contacts/presentation/widgets/contacts_access_view.dart';

/// Asks for the contacts: after a login, where the chats come next, and when
/// the user turns the switch on in the privacy settings.
class ContactsAccessPage extends StatelessWidget {
  const ContactsAccessPage({super.key});

  void _leave(BuildContext context) =>
      context.canPop() ? context.pop() : context.go(AppRouterName.home);

  @override
  Widget build(BuildContext context) => Scaffold(
    backgroundColor: AppColors.surface,
    appBar: context.canPop()
        ? AppBar(
            backgroundColor: AppColors.surface,
            foregroundColor: AppColors.textPrimary,
            elevation: 0,
          )
        : null,
    body: SafeArea(
      child: ContactsAccessView(
        onAnswer: (_) => _leave(context),
        onSkip: () => _leave(context),
      ),
    ),
  );
}
