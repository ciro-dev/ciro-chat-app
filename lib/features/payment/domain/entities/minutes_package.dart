import 'package:equatable/equatable.dart';

/// Translation minutes for sale, as the server lists them. The app holds no
/// price and no package of its own.
class MinutesPackage extends Equatable {
  const MinutesPackage({
    required this.packageId,
    required this.minutes,
    required this.priceHalalas,
    this.appleProductId,
  });

  final String packageId;
  final int minutes;
  final int priceHalalas;
  final String? appleProductId;

  @override
  List<Object?> get props => [packageId, minutes, priceHalalas, appleProductId];
}
