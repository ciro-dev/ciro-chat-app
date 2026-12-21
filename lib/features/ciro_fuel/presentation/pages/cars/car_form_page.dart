import 'dart:io' show Platform;

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../../../../core/routing/safe_pop.dart';

import '../../../../../core/services/system_settings_service.dart';
import '../../../domain/entities/fuel_enums.dart';
import '../../bloc/car_form_cubit.dart';
import '../../widgets/fuel_error_text.dart';
import '../../widgets/fuel_labels.dart';
import '../../widgets/fuel_page_text.dart';
import '../../widgets/fuel_style.dart';

/// Add or edit a car (FR-061 – FR-064). Save needs the server. There is no
/// photo field: the server picks the image from brand and model (API.md §5).
/// The optional **Car tag** row pairs the car's NFC tag by scanning it
/// (FR-069); the tag can't be typed.
class CarFormPage extends StatelessWidget {
  const CarFormPage({super.key, this.isAndroid, this.openSettings});

  /// Test seams.
  final bool? isAndroid;
  final SystemSettingsService? openSettings;

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<CarFormCubit, CarFormState>(
      listenWhen: (a, b) => a.saved == null && b.saved != null,
      listener: (context, state) {
        context.popIfCurrent(state.saved);
      },
      builder: (context, state) {
        final cubit = context.read<CarFormCubit>();
        final d = state.draft;
        return Scaffold(
          backgroundColor: FuelColors.background,
          appBar: FuelAppBar(
            title: Text(
              state.isEdit
                  ? 'fuel.cars.edit_title'.tr()
                  : 'fuel.cars.add_title'.tr(),
            ),
          ),
          body: FuelPageText(
            child: ListView(
              padding: FuelSizes.page,
              children: [
                _Field(
                  // The key carries the form version so a pre-filled edit
                  // rebuilds the field with its text.
                  fieldKey: 'car-brand',
                  label: 'fuel.cars.brand'.tr(),
                  value: d.brand,
                  onChanged: cubit.setBrand,
                  error: state.errorFor(CarFormField.brand),
                  errorPrefix: 'fuel.cars.errors',
                  version: state.editing?.id,
                ),
                _Field(
                  fieldKey: 'car-model',
                  label: 'fuel.cars.model'.tr(),
                  value: d.model,
                  onChanged: cubit.setModel,
                  error: state.errorFor(CarFormField.model),
                  errorPrefix: 'fuel.cars.errors',
                  version: state.editing?.id,
                ),
                _Field(
                  fieldKey: 'car-plate',
                  label: 'fuel.cars.plate'.tr(),
                  value: d.plateInput,
                  onChanged: cubit.setPlate,
                  error: state.errorFor(CarFormField.plate),
                  errorPrefix: 'fuel.cars.plate_error',
                  helper: 'fuel.cars.plate_help'.tr(),
                  caps: TextCapitalization.characters,
                  version: state.editing?.id,
                ),
                _Dropdown<VehicleCategory>(
                  fieldKey: 'car-vehicle',
                  label: 'fuel.cars.vehicle_category'.tr(),
                  values: VehicleCategory.values,
                  selected: d.vehicleCategory,
                  text: vehicleCategoryLabel,
                  onChanged: cubit.setVehicleCategory,
                ),
                _Dropdown<FuelType>(
                  fieldKey: 'car-fuel',
                  label: 'fuel.cars.fuel_type'.tr(),
                  values: FuelType.values,
                  selected: d.fuelType,
                  text: fuelTypeLabel,
                  onChanged: cubit.setFuelType,
                ),
                _Field(
                  fieldKey: 'car-tank',
                  label: 'fuel.cars.tank'.tr(),
                  value: d.tankCapacityInput,
                  onChanged: cubit.setTank,
                  error: state.errorFor(CarFormField.tank),
                  errorPrefix: 'fuel.cars.errors',
                  number: true,
                  decimal: true,
                  version: state.editing?.id,
                ),
                _Field(
                  fieldKey: 'car-km',
                  label: 'fuel.cars.km'.tr(),
                  value: d.lifetimeKmInput,
                  onChanged: cubit.setKm,
                  error: state.errorFor(CarFormField.km),
                  errorPrefix: 'fuel.cars.errors',
                  number: true,
                  version: state.editing?.id,
                ),
                if (state.showTag)
                  _TagRow(
                    state: state,
                    cubit: cubit,
                    android: isAndroid ?? Platform.isAndroid,
                    openSettings: openSettings ?? SystemSettingsService(),
                  ),
                const SizedBox(height: 8),
                Text(
                  'fuel.cars.ownership'.tr(),
                  style: const TextStyle(color: FuelColors.textSecondary),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    for (final c in OwnershipCategory.values)
                      ChoiceChip(
                        key: ValueKey('ownership-${c.name}'),
                        label: Text(ownershipLabel(c)),
                        selected: d.ownershipCategory == c,
                        onSelected: (_) => cubit.setOwnership(c),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                if (state.error != null) ...[
                  FuelErrorText(state.error!),
                  const SizedBox(height: 12),
                ],
                FilledButton(
                  key: const ValueKey('car-save'),
                  onPressed: state.canSave ? cubit.save : null,
                  child: Text(
                    state.sending
                        ? 'fuel.cars.saving'.tr()
                        : 'fuel.cars.save'.tr(),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

/// The car's NFC tag (FR-069): scanned, never typed. Only its last
/// characters are shown.
class _TagRow extends StatelessWidget {
  const _TagRow({
    required this.state,
    required this.cubit,
    required this.android,
    required this.openSettings,
  });

  final CarFormState state;
  final CarFormCubit cubit;
  final bool android;
  final SystemSettingsService openSettings;

  @override
  Widget build(BuildContext context) {
    final step = state.tagStep;
    final suffix = state.tagSuffixShown;
    final scanned = state.draft.tagId != null;
    final busy = state.sending;

    final String text;
    final List<Widget> actions;
    if (step == CarTagStep.scanning) {
      text = 'fuel.cars.tag.scanning'.tr();
      actions = [
        TextButton(
          key: const ValueKey('tag-cancel'),
          onPressed: cubit.cancelScan,
          child: Text('fuel.common.cancel'.tr()),
        ),
      ];
    } else if (scanned) {
      text = 'fuel.cars.tag.read'.tr(namedArgs: {'suffix': suffix ?? ''});
      actions = [
        TextButton(
          key: const ValueKey('tag-rescan'),
          onPressed: busy ? null : cubit.scanTag,
          child: Text('fuel.cars.tag.rescan'.tr()),
        ),
        TextButton(
          key: const ValueKey('tag-remove'),
          onPressed: busy ? null : cubit.removeTag,
          child: Text('fuel.cars.tag.remove'.tr()),
        ),
      ];
    } else {
      text = switch (step) {
        CarTagStep.off => 'fuel.cars.tag.nfc_off'.tr(),
        CarTagStep.notRead => 'fuel.cars.tag.not_read'.tr(),
        _ when state.keepsPairedTag =>
          suffix == null
              ? 'fuel.cars.detail.tag_paired'.tr()
              : 'fuel.cars.tag.paired'.tr(namedArgs: {'suffix': suffix}),
        _ => 'fuel.cars.tag.hint'.tr(),
      };
      actions = [
        TextButton(
          key: const ValueKey('tag-scan'),
          onPressed: busy ? null : cubit.scanTag,
          child: Text(
            state.keepsPairedTag
                ? 'fuel.cars.tag.replace'.tr()
                : 'fuel.cars.tag.scan'.tr(),
          ),
        ),
        if (step == CarTagStep.off && android)
          TextButton(
            key: const ValueKey('tag-nfc-settings'),
            onPressed: openSettings.openNfcSettings,
            child: Text('fuel.start.open_nfc_settings'.tr()),
          ),
      ];
    }

    final paired = scanned || state.keepsPairedTag;
    final warn = step == CarTagStep.off || step == CarTagStep.notRead;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        key: const ValueKey('car-tag-field'),
        padding: const EdgeInsets.fromLTRB(14, 12, 8, 4),
        decoration: BoxDecoration(
          color: warn ? FuelColors.warningLight : FuelColors.surface,
          borderRadius: BorderRadius.circular(FuelRadius.iconBox),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'fuel.cars.tag.label'.tr(),
              style: const TextStyle(color: FuelColors.textSecondary),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                if (step == CarTagStep.scanning)
                  const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                else
                  Icon(
                    paired ? Icons.nfc : Icons.nfc_outlined,
                    color: warn
                        ? FuelColors.warning
                        : paired
                        ? FuelColors.primaryDark
                        : FuelColors.textSecondary,
                  ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    text,
                    key: const ValueKey('tag-text'),
                    style: const TextStyle(height: 1.4),
                  ),
                ),
              ],
            ),
            Wrap(alignment: WrapAlignment.end, spacing: 4, children: actions),
          ],
        ),
      ),
    );
  }
}

class _Field extends StatelessWidget {
  const _Field({
    required this.fieldKey,
    required this.label,
    required this.value,
    required this.onChanged,
    required this.error,
    required this.errorPrefix,
    this.helper,
    this.number = false,
    this.decimal = false,
    this.caps = TextCapitalization.words,
    this.version,
  });

  final String fieldKey;
  final String label;
  final String value;
  final ValueChanged<String> onChanged;

  /// The error key (`required`, `mixedScripts`, …) or `null`.
  final String? error;
  final String errorPrefix;
  final String? helper;
  final bool number;
  final bool decimal;
  final TextCapitalization caps;

  /// Changes when the form is pre-filled for an edit.
  final String? version;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: TextFormField(
        key: ValueKey('$fieldKey-${version ?? 'new'}'),
        initialValue: value,
        onChanged: onChanged,
        textCapitalization: caps,
        keyboardType: number
            ? TextInputType.numberWithOptions(decimal: decimal)
            : TextInputType.text,
        decoration: InputDecoration(
          labelText: label,
          helperText: helper,
          helperMaxLines: 3,
          errorText: error == null ? null : '$errorPrefix.$error'.tr(),
          errorMaxLines: 3,
          filled: true,
          fillColor: FuelColors.surface,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(FuelRadius.iconBox),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }
}

class _Dropdown<T> extends StatelessWidget {
  const _Dropdown({
    required this.fieldKey,
    required this.label,
    required this.values,
    required this.selected,
    required this.text,
    required this.onChanged,
  });

  final String fieldKey;
  final String label;
  final List<T> values;
  final T? selected;
  final String Function(T) text;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: DropdownButtonFormField<T>(
        key: ValueKey('$fieldKey-${selected?.toString()}'),
        initialValue: selected,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: label,
          filled: true,
          fillColor: FuelColors.surface,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(FuelRadius.iconBox),
            borderSide: BorderSide.none,
          ),
        ),
        items: [
          for (final v in values)
            DropdownMenuItem<T>(value: v, child: Text(text(v))),
        ],
        onChanged: (v) {
          if (v != null) onChanged(v);
        },
      ),
    );
  }
}
