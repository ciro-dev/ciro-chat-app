import 'package:equatable/equatable.dart';

/// Who may see one part of the profile. The names are the API values.
enum PrivacyAudience { everyone, contacts, nobody }

/// The parts of the profile with their own audience. The names are the API
/// keys.
enum PrivacyField { lastSeen, profilePhoto, about, status }

class PrivacySettings extends Equatable {
  const PrivacySettings({
    required this.lastSeen,
    required this.profilePhoto,
    required this.about,
    required this.status,
  });

  final PrivacyAudience lastSeen;
  final PrivacyAudience profilePhoto;
  final PrivacyAudience about;
  final PrivacyAudience status;

  PrivacyAudience of(PrivacyField field) => switch (field) {
    PrivacyField.lastSeen => lastSeen,
    PrivacyField.profilePhoto => profilePhoto,
    PrivacyField.about => about,
    PrivacyField.status => status,
  };

  PrivacySettings withValue(PrivacyField field, PrivacyAudience value) =>
      PrivacySettings(
        lastSeen: field == PrivacyField.lastSeen ? value : lastSeen,
        profilePhoto: field == PrivacyField.profilePhoto ? value : profilePhoto,
        about: field == PrivacyField.about ? value : about,
        status: field == PrivacyField.status ? value : status,
      );

  @override
  List<Object?> get props => [lastSeen, profilePhoto, about, status];
}
