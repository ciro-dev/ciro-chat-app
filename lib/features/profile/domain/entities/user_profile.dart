import 'package:equatable/equatable.dart';

/// The signed-in user's own profile (`GET /users/me`).
class UserProfile extends Equatable {
  const UserProfile({
    required this.id,
    required this.name,
    this.phoneNumber = '',
    this.email = '',
    this.avatarUrl = '',
    this.ciroId = '',
    this.profileLink = '',
    this.bio = '',
    this.language = '',
    this.completionPercentage = 0,
  });

  /// The name the server gives an account created through OTP login.
  static const placeholderName = 'New User';

  final String id;
  final String name;
  final String phoneNumber;

  /// Empty until the user sets it. The server does not allow clearing it.
  final String email;

  /// As sent by the server: a relative path, a full URL, or empty.
  final String avatarUrl;

  /// Empty on a new account that has none yet.
  final String ciroId;

  /// What the user's QR code holds. It changes with [ciroId], so it is never
  /// stored: empty until the server answers, and while there is no [ciroId].
  final String profileLink;
  final String bio;
  final String language;

  /// 0 to 100, computed by the server.
  final int completionPercentage;

  /// The name the user chose, or empty while the account still has the
  /// server's placeholder.
  String get chosenName => name == placeholderName ? '' : name;

  @override
  List<Object?> get props => [
    id,
    name,
    phoneNumber,
    email,
    avatarUrl,
    ciroId,
    profileLink,
    bio,
    language,
    completionPercentage,
  ];
}
