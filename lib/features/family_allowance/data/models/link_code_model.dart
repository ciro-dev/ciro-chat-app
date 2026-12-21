import '../../domain/entities/family_role.dart';
import '../../domain/entities/link_code.dart';
import 'json_read.dart';

class LinkCodeModel extends LinkCode {
  const LinkCodeModel({
    required super.code,
    required super.qrPayload,
    required super.expiresAt,
    super.state,
    super.claimedBy,
  });

  static String qrPayloadFor(String code) => LinkCode.qrPayloadFor(code);

  static String? codeFromQrPayload(String? raw) =>
      LinkCode.codeFromQrPayload(raw);

  /// `POST /family/link-codes` → `{ code, qrPayload, expiresAt }`.
  factory LinkCodeModel.fromJson(Map<String, dynamic> json) {
    final code = readString(json['code']);
    final claimed = readMap(json['child']);
    return LinkCodeModel(
      code: code,
      qrPayload: readStringOrNull(json['qrPayload']) ?? qrPayloadFor(code),
      expiresAt: readDate(json['expiresAt']) ?? DateTime.now().toUtc(),
      state: LinkCodeState.fromWire(readStringOrNull(json['state'])),
      claimedBy: claimed == null ? null : familyMemberFromJson(claimed),
    );
  }

  static FamilyMember familyMemberFromJson(Map<String, dynamic> json) =>
      FamilyMember(
        id: readString(json['id'] ?? json['childId']),
        name: readString(json['name']),
        phone: readStringOrNull(json['phoneNumber'] ?? json['phone']),
        avatarUrl: readStringOrNull(json['avatarUrl']),
      );

  Map<String, Object?> toDbMap() => {
    'code': code,
    'qr_payload': qrPayload,
    'expires_at': toMillis(expiresAt),
    'state': state.wireName,
  };

  factory LinkCodeModel.fromDbMap(Map<String, Object?> row) => LinkCodeModel(
    code: readString(row['code']),
    qrPayload: readString(row['qr_payload']),
    expiresAt:
        readDate(row['expires_at']) ??
        DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    state: LinkCodeState.fromWire(readStringOrNull(row['state'])),
  );
}

class LinkPreviewModel extends LinkPreview {
  const LinkPreviewModel({
    required super.parentName,
    super.parentAvatarUrl,
    required super.expiresAt,
  });

  factory LinkPreviewModel.fromJson(Map<String, dynamic> json) {
    final parent = readMap(json['parent']) ?? const {};
    return LinkPreviewModel(
      parentName: readString(parent['name']),
      parentAvatarUrl: readStringOrNull(parent['avatarUrl']),
      expiresAt: readDate(json['expiresAt']) ?? DateTime.now().toUtc(),
    );
  }
}

class LinkClaimModel extends LinkClaim {
  const LinkClaimModel({required super.child, super.expiresAt});

  /// `familyLinkClaimed` socket payload: `{ child: { id, name, phoneNumber }, expiresAt }`.
  static LinkClaimModel? fromJson(Map<String, dynamic> json) {
    final child = readMap(json['child']);
    if (child == null) return null;
    return LinkClaimModel(
      child: LinkCodeModel.familyMemberFromJson(child),
      expiresAt: readDate(json['expiresAt']),
    );
  }
}
