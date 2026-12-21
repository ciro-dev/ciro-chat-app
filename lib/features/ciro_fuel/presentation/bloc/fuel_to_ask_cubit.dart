import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../domain/entities/fuel_enums.dart';
import '../../domain/entities/fuel_estimate.dart';
import '../../domain/entities/fuel_failure.dart';
import '../../domain/repositories/stations_repository.dart';
import '../../domain/rules/fuel_estimate.dart';

sealed class FuelToAskState extends Equatable {
  const FuelToAskState();

  @override
  List<Object?> get props => const [];
}

final class FuelToAskLoading extends FuelToAskState {
  const FuelToAskLoading();
}

final class FuelToAskReady extends FuelToAskState {
  const FuelToAskReady({
    required this.priceMilli,
    required this.updatedAt,
    this.estimate,
  });

  /// SAR × 1000 per liter.
  final int priceMilli;
  final DateTime updatedAt;

  /// About how much fits and what it costs (PU-041); `null` when the tank or
  /// the level before fueling is unknown, or the tank is full.
  final FuelEstimate? estimate;

  @override
  List<Object?> get props => [priceMilli, updatedAt, estimate];
}

final class FuelToAskError extends FuelToAskState {
  const FuelToAskError(this.code);

  final FuelErrorCode code;

  @override
  List<Object?> get props => [code];
}

/// The published price of the car's fuel for the "Fuel to ask for" step
/// (FR-037).
@injectable
class FuelToAskCubit extends Cubit<FuelToAskState> {
  FuelToAskCubit(this._stations) : super(const FuelToAskLoading());

  final StationsRepository _stations;

  /// [capacityMl] and [levelBeforeMl] give the estimate, when both are known.
  Future<void> load(
    FuelType? fuelType, {
    int? capacityMl,
    int? levelBeforeMl,
  }) async {
    emit(const FuelToAskLoading());
    final result = await _stations.refreshPrices();
    if (isClosed) return;
    result.match((f) => emit(FuelToAskError(f.code)), (prices) {
      final price = fuelType == null ? null : prices.priceMilli[fuelType];
      emit(
        price == null
            ? const FuelToAskError(FuelErrorCode.pricesUnavailable)
            : FuelToAskReady(
                priceMilli: price,
                updatedAt: prices.updatedAt,
                estimate: fuelEstimate(capacityMl, levelBeforeMl, price),
              ),
      );
    });
  }
}
