import 'package:equatable/equatable.dart';

/// Someone the user has blocked, as the list in the privacy settings shows
/// them. The server sends no photo and no phone number after a block.
class BlockedPerson extends Equatable {
  const BlockedPerson({
    required this.id,
    required this.name,
    required this.ciroId,
  });

  final String id;
  final String name;
  final String ciroId;

  @override
  List<Object?> get props => [id, name, ciroId];
}
