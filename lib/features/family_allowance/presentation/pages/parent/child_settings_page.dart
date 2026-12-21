import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/theme/app_colors.dart';
import '../../../../../core/theme/app_constants.dart';
import '../../../domain/entities/allowance_settings.dart';
import '../../../domain/entities/spending_category.dart';
import '../../bloc/child_settings_cubit.dart';
import '../../widgets/allowance_error_text.dart';
import '../../widgets/amount_input.dart';
import '../../widgets/category_chips.dart';

/// Parent: every allowance setting for one child, saved behind the device
/// unlock (FR-010..014, US1-6). Needs a [ChildSettingsCubit] above it.
class ChildSettingsPage extends StatefulWidget {
  const ChildSettingsPage({super.key});

  @override
  State<ChildSettingsPage> createState() => _ChildSettingsPageState();
}

class _ChildSettingsPageState extends State<ChildSettingsPage> {
  final _monthly = TextEditingController();
  final _daily = TextEditingController();
  final _perPurchase = TextEditingController();
  int _payoutDay = 1;
  Set<SpendingCategory> _blocked = {};
  List<SpendingCategory> _alwaysBlocked = SpendingCategory.alwaysBlocked;
  bool _notifications = true;
  bool _filled = false;

  @override
  void initState() {
    super.initState();
    final settings = context.read<ChildSettingsCubit>().state.settings;
    if (settings != null) _fill(settings);
  }

  @override
  void dispose() {
    _monthly.dispose();
    _daily.dispose();
    _perPurchase.dispose();
    super.dispose();
  }

  void _fill(AllowanceSettings settings) {
    _filled = true;
    _monthly.text = settings.monthlyAmount.toInputString();
    _daily.text = settings.dailyLimit.toInputString();
    _perPurchase.text = settings.perPurchaseMax.toInputString();
    _payoutDay = settings.payoutDay;
    _blocked = settings.blockedCategories.toSet();
    _alwaysBlocked = settings.alwaysBlockedCategories;
    _notifications = settings.purchaseNotifications;
  }

  String? _fieldError(ChildSettingsState state, SettingsField field) {
    final error = state.fieldErrors[field];
    return switch (error) {
      null => null,
      'invalid' => 'allowance.amount.invalid'.tr(),
      'zero' => 'allowance.settings.mustBePositive'.tr(),
      _ => allowanceErrorMessage(error),
    };
  }

  void _save() {
    FocusScope.of(context).unfocus();
    context.read<ChildSettingsCubit>().save(
      SettingsDraft(
        monthly: _monthly.text,
        dailyLimit: _daily.text,
        perPurchaseMax: _perPurchase.text,
        payoutDay: _payoutDay,
        blockedCategories: _blocked,
        purchaseNotifications: _notifications,
      ),
      reason: 'allowance.biometricReason'.tr(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<ChildSettingsCubit, ChildSettingsState>(
      listener: (context, state) {
        if (!_filled && state.settings != null)
          setState(() => _fill(state.settings!));
        if (state.status == ChildSettingsStatus.saved) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('allowance.settings.saved'.tr())),
          );
          context.pop();
        } else if (state.status == ChildSettingsStatus.failure &&
            state.settings != null) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(allowanceErrorMessage(state.errorCode))),
          );
        }
      },
      builder: (context, state) {
        final saving = state.status == ChildSettingsStatus.saving;
        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(title: Text('allowance.settings.title'.tr())),
          body: SafeArea(child: _body(state, saving)),
          bottomNavigationBar: state.settings == null
              ? null
              : SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(AppConstants.spacingMd),
                    child: ElevatedButton(
                      style: AppConstants.primaryButtonStyle,
                      onPressed: saving ? null : _save,
                      child: saving
                          ? const SizedBox(
                              width: 22,
                              height: 22,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : Text('allowance.settings.save'.tr()),
                    ),
                  ),
                ),
        );
      },
    );
  }

  Widget _body(ChildSettingsState state, bool saving) {
    final settings = state.settings;
    if (settings == null) {
      if (state.status == ChildSettingsStatus.failure) {
        return Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              AllowanceErrorText(state.errorCode, textAlign: TextAlign.center),
              TextButton(
                onPressed: context.read<ChildSettingsCubit>().retry,
                child: Text('allowance.retry'.tr()),
              ),
            ],
          ),
        );
      }
      return const Center(child: CircularProgressIndicator());
    }
    return AbsorbPointer(
      absorbing: saving,
      child: ListView(
        padding: const EdgeInsets.all(AppConstants.spacingMd),
        children: [
          AmountTextField(
            controller: _monthly,
            label: 'allowance.settings.monthlyAmount'.tr(),
            helperText: 'allowance.settings.monthlyAmountHint'.tr(),
            allowZero: true,
            errorText: _fieldError(state, SettingsField.monthly),
          ),
          const SizedBox(height: AppConstants.spacingMd),
          DropdownButtonFormField<int>(
            initialValue: _payoutDay,
            decoration: InputDecoration(
              labelText: 'allowance.settings.payoutDay'.tr(),
              helperText: 'allowance.settings.payoutDayNote'.tr(),
              helperMaxLines: 2,
              border: const OutlineInputBorder(),
            ),
            items: [
              for (var day = 1; day <= 31; day++)
                DropdownMenuItem(
                  value: day,
                  child: Text(
                    'allowance.settings.payoutDayValue'.tr(
                      namedArgs: {'day': '$day'},
                    ),
                  ),
                ),
            ],
            onChanged: (day) => setState(() => _payoutDay = day ?? _payoutDay),
          ),
          if (settings.nextPayoutDate != null &&
              settings.monthlyAmount.isPositive) ...[
            const SizedBox(height: AppConstants.spacingXs),
            Text(
              'allowance.settings.nextPayout'.tr(
                namedArgs: {'date': settings.nextPayoutDate!},
              ),
              style: const TextStyle(
                fontSize: 12,
                color: AppColors.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: AppConstants.spacingMd),
          AmountTextField(
            controller: _daily,
            label: 'allowance.settings.dailyLimit'.tr(),
            errorText: _fieldError(state, SettingsField.dailyLimit),
          ),
          const SizedBox(height: AppConstants.spacingMd),
          AmountTextField(
            controller: _perPurchase,
            label: 'allowance.settings.perPurchaseMax'.tr(),
            errorText: _fieldError(state, SettingsField.perPurchaseMax),
          ),
          const SizedBox(height: AppConstants.spacingLg),
          Text(
            'allowance.settings.blockedCategories'.tr(),
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: AppConstants.spacingSm),
          CategoryChips(
            blocked: _blocked,
            alwaysBlocked: _alwaysBlocked,
            onChanged: (next) => setState(() => _blocked = next),
          ),
          const SizedBox(height: AppConstants.spacingMd),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            title: Text('allowance.settings.purchaseNotifications'.tr()),
            value: _notifications,
            onChanged: (value) => setState(() => _notifications = value),
          ),
          const SizedBox(height: AppConstants.spacingXl),
        ],
      ),
    );
  }
}
