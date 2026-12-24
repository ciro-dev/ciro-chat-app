import 'package:equatable/equatable.dart';

/// Translation minutes for sale, as the server lists them. The app holds no
/// price and no package of its own.
class MinutesPackage extends Equatable {
  const MinutesPackage({
    required this.packageId,
    required this.minutes,
    required this.priceHalalas,
    this.appleProductId,
    this.storePrice,
  });

  final String packageId;
  final int minutes;
  final int priceHalalas;
  final String? appleProductId;

  /// Apple's own price with its currency. Where it is set, it is what the
  /// user pays, and [priceHalalas] is not shown.
  final String? storePrice;

  MinutesPackage soldFor(String storePrice) => MinutesPackage(
    packageId: packageId,
    minutes: minutes,
    priceHalalas: priceHalalas,
    appleProductId: appleProductId,
    storePrice: storePrice,
  );

  @override
  List<Object?> get props => [
    packageId,
    minutes,
    priceHalalas,
    appleProductId,
    storePrice,
  ];
}
