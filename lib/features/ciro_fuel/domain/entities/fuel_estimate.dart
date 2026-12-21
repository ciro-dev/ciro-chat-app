import 'package:equatable/equatable.dart';

/// The fueling screen's estimate (PU-041): about how much fits in the tank
/// and what it costs at the published price. Shown as approximate, never sent
/// or checked. Built only by `fuelEstimate`.
class FuelEstimate extends Equatable {
  const FuelEstimate({required this.expectedMl, required this.amountHalalas});

  final int expectedMl;
  final int amountHalalas;

  @override
  List<Object?> get props => [expectedMl, amountHalalas];
}
