import '../../domain/entities/notification_settings.dart';
import '../../domain/entities/privacy_settings.dart';

class PrivacySettingsModel extends PrivacySettings {
  const PrivacySettingsModel({
    required super.lastSeen,
    required super.profilePhoto,
    required super.about,
    required super.status,
  });

  /// A missing key takes the server's default for a user who never saved
  /// privacy settings.
  factory PrivacySettingsModel.fromJson(Map<String, dynamic> json) {
    PrivacyAudience read(PrivacyField field, PrivacyAudience fallback) =>
        PrivacyAudience.values.asNameMap()[json[field.name]] ?? fallback;
    return PrivacySettingsModel(
      lastSeen: read(PrivacyField.lastSeen, PrivacyAudience.contacts),
      profilePhoto: read(PrivacyField.profilePhoto, PrivacyAudience.everyone),
      about: read(PrivacyField.about, PrivacyAudience.contacts),
      status: read(PrivacyField.status, PrivacyAudience.contacts),
    );
  }
}

class NotificationSettingsModel extends NotificationSettings {
  const NotificationSettingsModel({
    required super.messages,
    required super.calls,
    required super.status,
    required super.app,
  });

  /// A missing key is on, the server's default.
  factory NotificationSettingsModel.fromJson(Map<String, dynamic> json) {
    bool read(NotificationSwitch key) => json[key.name] != false;
    return NotificationSettingsModel(
      messages: read(NotificationSwitch.messages),
      calls: read(NotificationSwitch.calls),
      status: read(NotificationSwitch.status),
      app: read(NotificationSwitch.app),
    );
  }
}
