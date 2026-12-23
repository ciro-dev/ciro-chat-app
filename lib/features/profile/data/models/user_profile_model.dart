import 'dart:convert';

import '../../domain/entities/user_profile.dart';

class UserProfileModel extends UserProfile {
  const UserProfileModel({
    required super.id,
    required super.name,
    super.phoneNumber,
    super.email,
    super.avatarUrl,
    super.ciroId,
    super.profileLink,
    super.bio,
    super.language,
    super.completionPercentage,
  });

  factory UserProfileModel.fromJson(Map<String, dynamic> json) {
    final completion = json['completionPercentage'];
    return UserProfileModel(
      id: (json['_id'] ?? json['id'])?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      phoneNumber: json['phoneNumber']?.toString() ?? '',
      email: json['email']?.toString() ?? '',
      avatarUrl: json['avatarUrl']?.toString() ?? '',
      ciroId: json['ciroId']?.toString() ?? '',
      profileLink: json['profileLink']?.toString() ?? '',
      bio: json['bio']?.toString() ?? '',
      language: json['language']?.toString() ?? '',
      completionPercentage: completion is num
          ? completion.toInt().clamp(0, 100)
          : 0,
    );
  }

  /// Reads the profile stored on the device; `null` when it is missing or
  /// unreadable.
  static UserProfileModel? tryDecode(String? stored) {
    if (stored == null || stored.isEmpty) return null;
    try {
      final json = jsonDecode(stored);
      if (json is! Map) return null;
      final profile = UserProfileModel.fromJson(
        Map<String, dynamic>.from(json),
      );
      return profile.id.isEmpty ? null : profile;
    } on FormatException {
      return null;
    }
  }

  /// The JSON to store on the device. `profileLink` is left out: see
  /// [UserProfile.profileLink].
  String encode() => jsonEncode({
    '_id': id,
    'name': name,
    'phoneNumber': phoneNumber,
    'email': email,
    'avatarUrl': avatarUrl,
    'ciroId': ciroId,
    'bio': bio,
    'language': language,
    'completionPercentage': completionPercentage,
  });
}
