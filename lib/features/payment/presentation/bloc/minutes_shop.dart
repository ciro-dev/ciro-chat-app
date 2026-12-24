import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:fpdart/fpdart.dart';
import 'package:injectable/injectable.dart';

import '../../../ciro_fuel/domain/entities/fuel_failure.dart';
import '../../domain/entities/minutes_package.dart';
import '../../domain/repositories/minutes_repository.dart';

/// The packages for sale now. One for the whole app: every way into the buy
/// screen shows only while this list has something in it.
@lazySingleton
class MinutesShop extends Cubit<List<MinutesPackage>> {
  MinutesShop(this._repository) : super(const []);

  final MinutesRepository _repository;

  /// Reads the packages again. After a failure the last known ones stay.
  Future<Either<FuelFailure, List<MinutesPackage>>> load() async {
    final result = await _repository.packages();
    if (!isClosed) result.match((_) {}, emit);
    return result;
  }
}
