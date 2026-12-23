import '../../domain/entities/public_profile.dart';

class PublicProfileModel extends PublicProfile {
  const PublicProfileModel({
    required super.id,
    required super.name,
    required super.ciroId,
    super.avatarUrl,
    super.bio,
  });

  factory PublicProfileModel.fromJson(Map<String, dynamic> json) =>
      PublicProfileModel(
        id: (json['_id'] ?? json['id'])?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        ciroId: json['ciroId']?.toString() ?? '',
        avatarUrl: json['avatarUrl']?.toString() ?? '',
        bio: json['bio']?.toString() ?? '',
      );
}
