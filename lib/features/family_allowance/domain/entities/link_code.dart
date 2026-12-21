import 'package:equatable/equatable.dart';

import 'family_role.dart';

enum LinkCodeState {
  issued('issued'),
  claimed('claimed');

  const LinkCodeState(this.wireName);

  final String wireName;

  static LinkCodeState fromWire(String? value) =>
      value == claimed.wireName ? claimed : issued;
}

class LinkCode extends Equatable {
  final String code;
  final String qrPayload;
  final DateTime expiresAt;
  final LinkCodeState state;
  final FamilyMember? claimedBy;

  const LinkCode({
    required this.code,
    required this.qrPayload,
    required this.expiresAt,
    this.state = LinkCodeState.issued,
    this.claimedBy,
  });

  static String qrPayloadFor(String code) => 'cirochat://family/link?c=$code';

  /// Reads the code from `cirochat://family/link?c=<code>`; anything else
  /// (other schemes, hosts, paths or characters) returns null.
  static String? codeFromQrPayload(String? raw) {
    if (raw == null) return null;
    final uri = Uri.tryParse(raw.trim());
    if (uri == null) return null;
    if (uri.scheme != 'cirochat' ||
        uri.host != 'family' ||
        uri.path != '/link') {
      return null;
    }
    final code = uri.queryParameters['c'];
    if (code == null || code.isEmpty || code.length > 64) return null;
    if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(code)) return null;
    return code;
  }

  LinkCode copyWith({LinkCodeState? state, FamilyMember? claimedBy}) =>
      LinkCode(
        code: code,
        qrPayload: qrPayload,
        expiresAt: expiresAt,
        state: state ?? this.state,
        claimedBy: claimedBy ?? this.claimedBy,
      );

  @override
  List<Object?> get props => [code, qrPayload, expiresAt, state, claimedBy];
}

/// What a child sees after scanning, before confirming (no side effects).
class LinkPreview extends Equatable {
  final String parentName;
  final String? parentAvatarUrl;
  final DateTime expiresAt;

  const LinkPreview({
    required this.parentName,
    this.parentAvatarUrl,
    required this.expiresAt,
  });

  @override
  List<Object?> get props => [parentName, parentAvatarUrl, expiresAt];
}

/// Sent to the parent's QR screen when a child claims the code.
class LinkClaim extends Equatable {
  final FamilyMember child;
  final DateTime? expiresAt;

  const LinkClaim({required this.child, this.expiresAt});

  @override
  List<Object?> get props => [child, expiresAt];
}
