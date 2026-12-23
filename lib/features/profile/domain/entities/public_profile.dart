import 'package:equatable/equatable.dart';

/// Another user, found by Ciro ID. A photo or bio the user hides arrives
/// empty, exactly like one that was never set.
class PublicProfile extends Equatable {
  const PublicProfile({
    required this.id,
    required this.name,
    required this.ciroId,
    this.avatarUrl = '',
    this.bio = '',
  });

  final String id;
  final String name;
  final String ciroId;
  final String avatarUrl;
  final String bio;

  @override
  List<Object?> get props => [id, name, ciroId, avatarUrl, bio];
}
