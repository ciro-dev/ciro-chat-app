import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../domain/entities/car.dart';
import '../../domain/entities/car_draft.dart';
import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_failure.dart';
import '../../domain/repositories/cars_repository.dart';
import '../../domain/rules/car_input_rules.dart';
import '../../domain/rules/plate_rules.dart';
import '../../domain/rules/tag_suffix.dart';
import '../../domain/services/car_tag_reader.dart';

enum CarFormField { brand, model, plate, tank, km }

/// The **Car tag** row (FR-069).
enum CarTagStep {
  /// NFC not checked yet: the row is hidden.
  checking,

  /// The phone can't read NFC: the row is hidden and the car is saved
  /// without a tag.
  unavailable,

  /// NFC is turned off: the row links to the setting.
  off,

  /// Ready to scan.
  idle,

  /// The NFC session is open; the owner holds the phone to the tag.
  scanning,

  /// The session ended without a tag (cancelled or timed out).
  notRead,
}

class CarFormState extends Equatable {
  const CarFormState({
    this.draft = const CarDraft(),
    this.editing,
    this.touched = const {},
    this.sending = false,
    this.error,
    this.saved,
    this.tagStep = CarTagStep.checking,
  });

  final CarDraft draft;
  final CarTagStep tagStep;

  /// The row shows only when the phone has NFC (FR-069).
  bool get showTag =>
      tagStep != CarTagStep.checking && tagStep != CarTagStep.unavailable;

  /// What the owner sees of the tag: the one just scanned, else the car's
  /// paired one. Never the full UID.
  String? get tagSuffixShown =>
      draft.tagId != null ? tagSuffix(draft.tagId) : editing?.tagSuffix;

  /// The car being edited already has a tag and none was scanned.
  bool get keepsPairedTag => draft.tagId == null && (editing?.hasTag ?? false);

  /// The car being edited, or `null` when adding.
  final Car? editing;

  /// Fields the user has typed in: errors show only for these.
  final Set<CarFormField> touched;
  final bool sending;

  /// Why the last Save failed.
  final FuelErrorCode? error;

  /// Set once the server has the car.
  final Car? saved;

  bool get isEdit => editing != null;

  /// The error key under `fuel.cars.errors.` (or `plate_error.`), per field.
  String? errorFor(CarFormField field) {
    if (!touched.contains(field)) return null;
    return _rawError(field);
  }

  String? _rawError(CarFormField field) => switch (field) {
    CarFormField.brand => draft.brand.trim().isEmpty ? 'required' : null,
    CarFormField.model => draft.model.trim().isEmpty ? 'required' : null,
    CarFormField.plate => PlateRules.validate(draft.plateInput).error?.name,
    CarFormField.tank => CarInputRules.parseLiters(
      draft.tankCapacityInput,
    ).error,
    CarFormField.km => CarInputRules.parseKm(draft.lifetimeKmInput).error,
  };

  /// Save is enabled only when every required field is valid and nothing is
  /// being sent (FR-061).
  bool get canSave =>
      !sending &&
      saved == null &&
      tagStep != CarTagStep.scanning &&
      CarFormField.values.every((f) => _rawError(f) == null) &&
      draft.vehicleCategory != null &&
      draft.fuelType != null;

  CarFormState copyWith({
    CarDraft? draft,
    Set<CarFormField>? touched,
    bool? sending,
    FuelErrorCode? error,
    bool clearError = false,
    Car? saved,
    CarTagStep? tagStep,
  }) => CarFormState(
    draft: draft ?? this.draft,
    editing: editing,
    touched: touched ?? this.touched,
    sending: sending ?? this.sending,
    error: clearError ? null : (error ?? this.error),
    saved: saved ?? this.saved,
    tagStep: tagStep ?? this.tagStep,
  );

  @override
  List<Object?> get props => [
    draft,
    editing,
    touched,
    sending,
    error,
    saved,
    tagStep,
  ];
}

/// Add and edit car (FR-061 – FR-064, FR-069). A save needs the server:
/// there is no offline queue. The tag is read through [CarTagReader]; this
/// cubit never touches the NFC plugin (constitution I).
@injectable
class CarFormCubit extends Cubit<CarFormState> {
  CarFormCubit(this._cars, this._tags) : super(const CarFormState());

  final CarsRepository _cars;
  final CarTagReader _tags;

  /// The owner tapped Cancel: the empty read that follows is not a failure.
  bool _cancelling = false;

  /// Whether the phone can read the tag. Call once when the form opens.
  Future<void> checkTagAvailability() async {
    final a = await _tags.availability();
    if (isClosed || state.tagStep == CarTagStep.scanning) return;
    emit(state.copyWith(tagStep: _stepFor(a)));
  }

  static CarTagStep _stepFor(TagAvailability a) => switch (a) {
    TagAvailability.enabled => CarTagStep.idle,
    TagAvailability.disabled => CarTagStep.off,
    TagAvailability.unsupported => CarTagStep.unavailable,
  };

  /// Reads the tag UID and keeps it in the draft. NFC is checked again first,
  /// so turning it on in the settings and coming back just works.
  Future<void> scanTag() async {
    if (state.sending || state.tagStep == CarTagStep.scanning) return;
    final step = _stepFor(await _tags.availability());
    if (isClosed) return;
    if (step != CarTagStep.idle) {
      emit(state.copyWith(tagStep: step));
      return;
    }
    _cancelling = false;
    emit(state.copyWith(tagStep: CarTagStep.scanning));
    final id = await _tags.readTagId();
    if (isClosed) return;
    if (id == null || id.isEmpty) {
      emit(
        state.copyWith(
          tagStep: _cancelling ? CarTagStep.idle : CarTagStep.notRead,
        ),
      );
      _cancelling = false;
      return;
    }
    emit(
      state.copyWith(
        draft: state.draft.copyWith(tagId: id),
        tagStep: CarTagStep.idle,
        // A new tag answers "already paired with another car".
        clearError: state.error == FuelErrorCode.tagTaken,
      ),
    );
  }

  /// Ends the open NFC session; [scanTag] then goes back to idle.
  Future<void> cancelScan() async {
    if (state.tagStep != CarTagStep.scanning) return;
    _cancelling = true;
    await _tags.stop();
  }

  /// Drops the tag just scanned. An edited car keeps its paired tag:
  /// unpairing is on the car's screen, after a confirmation.
  void removeTag() => emit(
    state.copyWith(
      draft: state.draft.copyWith(clearTag: true),
      tagStep: state.tagStep == CarTagStep.notRead
          ? CarTagStep.idle
          : state.tagStep,
    ),
  );

  /// Fills the form from [car] for an edit.
  void startEdit(Car car) {
    String liters(int? ml) {
      if (ml == null) return '';
      final whole = ml ~/ 1000;
      final frac = (ml % 1000)
          .toString()
          .padLeft(3, '0')
          .replaceFirst(RegExp(r'0+$'), '');
      return frac.isEmpty ? '$whole' : '$whole.$frac';
    }

    emit(
      CarFormState(
        editing: car,
        tagStep: state.tagStep,
        draft: CarDraft(
          brand: car.brand,
          model: car.model,
          plateInput: car.licensePlate,
          vehicleCategory: car.vehicleCategory,
          fuelType: car.fuelType,
          tankCapacityInput: liters(car.tankCapacityMl),
          lifetimeKmInput: '${car.lifetimeKm}',
          ownershipCategory: car.ownershipCategory ?? OwnershipCategory.private,
        ),
      ),
    );
  }

  void _edit(CarDraft draft, CarFormField? field) => emit(
    state.copyWith(
      draft: draft,
      touched: field == null ? null : {...state.touched, field},
      clearError: true,
    ),
  );

  void setBrand(String v) =>
      _edit(state.draft.copyWith(brand: v), CarFormField.brand);
  void setModel(String v) =>
      _edit(state.draft.copyWith(model: v), CarFormField.model);
  void setPlate(String v) =>
      _edit(state.draft.copyWith(plateInput: v), CarFormField.plate);
  void setTank(String v) =>
      _edit(state.draft.copyWith(tankCapacityInput: v), CarFormField.tank);
  void setKm(String v) =>
      _edit(state.draft.copyWith(lifetimeKmInput: v), CarFormField.km);
  void setVehicleCategory(VehicleCategory v) =>
      _edit(state.draft.copyWith(vehicleCategory: v), null);
  void setFuelType(FuelType v) =>
      _edit(state.draft.copyWith(fuelType: v), null);
  void setOwnership(OwnershipCategory v) =>
      _edit(state.draft.copyWith(ownershipCategory: v), null);

  Future<void> save() async {
    if (!state.canSave) return;
    emit(state.copyWith(sending: true, clearError: true));
    final editing = state.editing;
    final result = editing == null
        ? await _cars.addCar(state.draft)
        : await _cars.updateCar(editing.id, state.draft);
    if (isClosed) return;
    result.fold(
      (f) => emit(
        state.copyWith(
          sending: false,
          error: f.code,
          // The tag is on another car: drop it and keep everything else, so
          // the owner can scan another one or save without it.
          draft: f.code == FuelErrorCode.tagTaken
              ? state.draft.copyWith(clearTag: true)
              : null,
        ),
      ),
      (car) => emit(state.copyWith(sending: false, saved: car)),
    );
  }

  @override
  Future<void> close() async {
    await _tags.stop();
    return super.close();
  }
}
