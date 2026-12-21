import 'package:easy_localization/easy_localization.dart';

import '../../domain/entities/fuel_enums.dart';

String fuelTypeLabel(FuelType type) => 'fuel.fuel_types.${type.name}'.tr();

String vehicleCategoryLabel(VehicleCategory c) =>
    'fuel.cars.vehicle.${c.name}'.tr();

String ownershipLabel(OwnershipCategory c) =>
    'fuel.cars.ownership_category.${c.name}'.tr();
