import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:easy_localization/easy_localization.dart';

import '../../domain/entities/notification_settings.dart';
import '../bloc/notification_settings_cubit.dart';
import '../widgets/profile_failure_text.dart';

class NotificationScreen extends StatelessWidget {
  const NotificationScreen({super.key});

  static String _titleKey(NotificationSwitch key) => switch (key) {
    NotificationSwitch.messages => 'notif_message',
    NotificationSwitch.calls => 'notif_call',
    NotificationSwitch.status => 'notif_status',
    NotificationSwitch.app => 'notif_app',
  };

  Future<void> _change(
    BuildContext context,
    NotificationSwitch key,
    bool value,
  ) async {
    final failure = await context.read<NotificationSettingsCubit>().change(
      key,
      value,
    );
    if (failure == null || !context.mounted) return;
    showProfileMessage(context, profileFailureText(failure));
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
          'notif_settings_title'.tr(),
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
      body: BlocBuilder<NotificationSettingsCubit, NotificationSettingsState>(
        builder: (context, state) {
          final cubit = context.read<NotificationSettingsCubit>();
          final settings = state.settings;
          if (settings == null) {
            final failure = state.failure;
            return failure == null
                ? const ProfileLoading()
                : ProfileLoadError(failure: failure, onRetry: cubit.load);
          }
          return ListView(
            padding: const EdgeInsets.symmetric(
              horizontal: 16.0,
              vertical: 16.0,
            ),
            children: [
              for (final key in NotificationSwitch.values)
                _buildToggleItem(
                  _titleKey(key).tr(),
                  settings.of(key),
                  (value) => _change(context, key, value),
                ),
              _buildToggleItem(
                'notif_vibrate'.tr(),
                state.vibrate,
                cubit.setVibrate,
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildToggleItem(
    String title,
    bool value,
    ValueChanged<bool> onChanged,
  ) {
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
          trailing: Switch(
            value: value,
            onChanged: onChanged,
            activeColor: Colors.white,
            activeTrackColor: const Color(0xFF4CA440),
            inactiveThumbColor: Colors.white,
            inactiveTrackColor: Colors.grey[300],
          ),
        ),
      ),
    );
  }
}
