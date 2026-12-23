import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/routing/app_router.dart';
import '../../domain/entities/user_profile.dart';
import '../bloc/profile_cubit.dart';
import '../bloc/profile_form_cubit.dart';
import '../widgets/profile_avatar.dart';
import '../widgets/profile_failure_text.dart';

/// Edits the profile. It opens from the profile screen, and also right after a
/// login, where nothing is below it to go back to.
class ProfileInfoScreen extends StatefulWidget {
  const ProfileInfoScreen({super.key});

  @override
  State<ProfileInfoScreen> createState() => _ProfileInfoScreenState();
}

class _ProfileInfoScreenState extends State<ProfileInfoScreen> {
  static const _maxNameLength = 50;
  static const _maxBioLength = 150;
  static const _maxCiroIdLength = 30;

  final _nameController = TextEditingController();
  final _bioController = TextEditingController();
  final _ciroIdController = TextEditingController();
  final _emailController = TextEditingController();

  /// What the fields were last filled from.
  UserProfile? _shown;

  @override
  void initState() {
    super.initState();
    final cubit = context.read<ProfileCubit>();
    _fill(cubit.state.profile);
    if (cubit.state.profile == null && !cubit.state.loading) cubit.load();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _bioController.dispose();
    _ciroIdController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  /// Shows [profile] in every field the user has not edited.
  void _fill(UserProfile? profile) {
    if (profile == null) return;
    final shown = _shown;
    void fill(
      TextEditingController controller,
      String Function(UserProfile profile) valueOf,
    ) {
      final untouched =
          controller.text == (shown == null ? '' : valueOf(shown));
      if (untouched) controller.text = valueOf(profile);
    }

    fill(_nameController, (p) => p.chosenName);
    fill(_bioController, (p) => p.bio);
    fill(_ciroIdController, (p) => p.ciroId);
    fill(_emailController, (p) => p.email);
    _shown = profile;
  }

  void _submit() {
    FocusScope.of(context).unfocus();
    context.read<ProfileFormCubit>().submit(
      name: _nameController.text,
      bio: _bioController.text,
      ciroId: _ciroIdController.text,
      email: _emailController.text,
    );
  }

  void _onFormChanged(BuildContext context, ProfileFormState state) {
    final failure = state.failure;
    if (failure != null) {
      showProfileMessage(context, profileFailureText(failure));
    }
    if (!state.saved) return;
    if (context.canPop()) {
      context.pop();
    } else {
      context.go(AppRouterName.profileVerificationWelcome);
    }
  }

  String? _ciroIdError(BuildContext context, ProfileFormState form) {
    final next = form.nextCiroIdChange;
    return switch (form.ciroIdError) {
      null => null,
      CiroIdError.missing => 'profile_ciro_id_required'.tr(),
      CiroIdError.invalid => 'profile_ciro_id_invalid'.tr(),
      CiroIdError.taken => 'profile_ciro_id_taken'.tr(),
      CiroIdError.tooSoon when next == null =>
        'profile_ciro_id_too_soon_no_date'.tr(),
      CiroIdError.tooSoon => 'profile_ciro_id_too_soon'.tr(
        namedArgs: {
          'date': DateFormat.yMMMMd(
            context.locale.toString(),
          ).format(next!.toLocal()),
        },
      ),
    };
  }

  String? _emailError(ProfileFormState form) => switch (form.emailError) {
    null => null,
    EmailError.missing => 'profile_email_required'.tr(),
    EmailError.invalid => 'profile_email_invalid'.tr(),
  };

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        centerTitle: true,
        title: Text(
          'profile_info_title'.tr(),
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            color: Colors.black87,
          ),
        ),
        iconTheme: const IconThemeData(color: Colors.black87),
        leading: context.canPop()
            ? IconButton(
                icon: const Icon(Icons.arrow_back),
                onPressed: () => context.pop(),
              )
            : null,
      ),
      body: BlocListener<ProfileFormCubit, ProfileFormState>(
        listener: _onFormChanged,
        child: BlocConsumer<ProfileCubit, ProfileState>(
          listenWhen: (previous, current) =>
              previous.profile != current.profile,
          listener: (_, state) => _fill(state.profile),
          builder: (context, state) => SingleChildScrollView(
            padding: const EdgeInsets.all(24.0),
            child: Column(
              children: [
                const SizedBox(height: 24),
                const EditableProfileAvatar(radius: 56, badgeIconSize: 20),
                const SizedBox(height: 48),
                if (state.profile != null)
                  _buildFields(context)
                else if (state.loadFailure != null && !state.loading)
                  ProfileLoadError(
                    failure: state.loadFailure!,
                    onRetry: context.read<ProfileCubit>().load,
                  )
                else
                  const ProfileLoading(),
              ],
            ),
          ),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24.0),
          child: SizedBox(height: 56, child: _buildSaveButton(context)),
        ),
      ),
    );
  }

  Widget _buildFields(BuildContext context) {
    final form = context.watch<ProfileFormCubit>().state;
    return Column(
      children: [
        _buildField(
          controller: _nameController,
          label: 'profile_name_hint'.tr(),
          enabled: !form.saving,
          maxLength: _maxNameLength,
          errorText: form.nameMissing ? 'profile_name_required'.tr() : null,
        ),
        const SizedBox(height: 16),
        _buildField(
          controller: _bioController,
          label: 'profile_about_hint'.tr(),
          enabled: !form.saving,
          maxLength: _maxBioLength,
          maxLines: 3,
        ),
        const SizedBox(height: 16),
        _buildField(
          controller: _ciroIdController,
          label: 'profile_ciro_id_label'.tr(),
          enabled: !form.saving,
          maxLength: _maxCiroIdLength,
          helperText: 'profile_ciro_id_rule'.tr(),
          errorText: _ciroIdError(context, form),
          isIdentifier: true,
        ),
        const SizedBox(height: 16),
        _buildField(
          controller: _emailController,
          label: 'profile_email_hint'.tr(),
          enabled: !form.saving,
          keyboardType: TextInputType.emailAddress,
          errorText: _emailError(form),
          isIdentifier: true,
        ),
      ],
    );
  }

  Widget _buildField({
    required TextEditingController controller,
    required String label,
    required bool enabled,
    int? maxLength,
    int maxLines = 1,
    String? helperText,
    String? errorText,
    TextInputType? keyboardType,
    bool isIdentifier = false,
  }) {
    OutlineInputBorder border(Color color, {double width = 1}) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(16),
          borderSide: BorderSide(color: color, width: width),
        );
    const green = Color(0xFF4CAF50);
    return TextField(
      controller: controller,
      enabled: enabled,
      minLines: 1,
      maxLines: maxLines,
      keyboardType: keyboardType,
      autocorrect: !isIdentifier,
      enableSuggestions: !isIdentifier,
      maxLength: maxLength,
      inputFormatters: [if (maxLength != null) _CodeUnitLimit(maxLength)],
      onChanged: (_) => context.read<ProfileFormCubit>().clearErrors(),
      style: const TextStyle(color: Colors.black),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: TextStyle(color: Colors.grey[800]),
        floatingLabelStyle: TextStyle(color: Colors.grey[800]),
        helperText: helperText,
        helperMaxLines: 3,
        helperStyle: TextStyle(color: Colors.grey[600]),
        errorText: errorText,
        errorMaxLines: 3,
        errorStyle: const TextStyle(color: Colors.red),
        counterStyle: TextStyle(color: Colors.grey[600]),
        border: border(green),
        enabledBorder: border(green),
        disabledBorder: border(Colors.grey),
        focusedBorder: border(green, width: 2),
        errorBorder: border(Colors.red),
        focusedErrorBorder: border(Colors.red, width: 2),
      ),
    );
  }

  Widget _buildSaveButton(BuildContext context) {
    final saving = context.select<ProfileFormCubit, bool>(
      (cubit) => cubit.state.saving,
    );
    // Both answers carry the whole profile, so saving during an upload could
    // end with the older one on screen.
    final uploading = context.select<ProfileCubit, bool>(
      (cubit) => cubit.state.uploadingAvatar,
    );
    return ElevatedButton(
      onPressed: saving || uploading ? null : _submit,
      style: ElevatedButton.styleFrom(
        backgroundColor: const Color(0xFF4CAF50),
        disabledBackgroundColor: const Color(0x994CAF50),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      child: saving
          ? const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(
                color: Colors.white,
                strokeWidth: 2.5,
              ),
            )
          : Text(
              'profile_save_info_btn'.tr(),
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
    );
  }
}

/// `maxLength` counts what the user sees as one character; the server counts
/// UTF-16 units, so an emoji or an Arabic letter with a diacritic is 2 or more.
class _CodeUnitLimit extends TextInputFormatter {
  _CodeUnitLimit(this.max);

  final int max;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) =>
      newValue.text.length <= max || newValue.text.length < oldValue.text.length
      ? newValue
      : oldValue;
}
