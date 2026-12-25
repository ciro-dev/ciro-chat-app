import 'dart:convert';
import 'package:equatable/equatable.dart';
import 'package:ciro_chat_app/features/chat/domain/entities/message.dart';

enum ChatRoomType { PRIVATE, GROUP }

class ChatSession extends Equatable {
  final String id; // Room ID (MongoDB room _id). Empty = JIT pending.
  final String name; // Other user's display name or group name
  final String lastMessage;
  final DateTime timestamp;
  final int unreadCount;
  final bool isOnline;
  final String avatarUrl;
  final String phoneNumber;
  final String lastMessageSenderId;
  final MessageStatus lastMessageStatus;
  final String
  lastMessageId; // FR-020: tracks the latest message for scoped status
  final ChatRoomType type; // New field
  final List<String> participants; // New field for group chat
  final List<String> admins; // New field
  final String description; // New field for group description

  /// The other person's user id in a private chat, empty in a group. Needed
  /// to block or report them, and to create the room of a chat that has none
  /// yet (ContactsScreen sets it before navigating).
  final String contactUserId;

  ChatSession({
    required this.id,
    required this.name,
    required this.lastMessage,
    required this.timestamp,
    this.unreadCount = 0,
    this.isOnline = false,
    required this.avatarUrl,
    required this.phoneNumber,
    this.lastMessageSenderId = '',
    this.lastMessageStatus = MessageStatus.pending,
    this.lastMessageId = '',
    this.contactUserId = '',
    this.type = ChatRoomType.PRIVATE, // Default to private
    this.participants = const [],
    this.admins = const [],
    this.description = '',
  });

  @override
  List<Object?> get props => [
    id,
    name,
    lastMessage,
    timestamp,
    unreadCount,
    isOnline,
    avatarUrl,
    phoneNumber,
    lastMessageSenderId,
    lastMessageStatus,
    lastMessageId,
    contactUserId,
    type,
    participants,
    admins,
    description,
  ];

  /// Creates a copy with specific fields overridden.
  /// Used by ContactsScreen to zero-out the room [id] and signal a JIT flow
  /// while preserving the contact's User ID in a separate field.
  ChatSession copyWith({
    String? id,
    String? name,
    String? lastMessage,
    DateTime? timestamp,
    int? unreadCount,
    bool? isOnline,
    String? avatarUrl,
    String? phoneNumber,
    String? lastMessageSenderId,
    MessageStatus? lastMessageStatus,
    String? lastMessageId,
    String? contactUserId,
    ChatRoomType? type,
    List<String>? participants,
    List<String>? admins,
    String? description,
  }) {
    return ChatSession(
      id: id ?? this.id,
      name: name ?? this.name,
      lastMessage: lastMessage ?? this.lastMessage,
      timestamp: timestamp ?? this.timestamp,
      unreadCount: unreadCount ?? this.unreadCount,
      isOnline: isOnline ?? this.isOnline,
      avatarUrl: avatarUrl ?? this.avatarUrl,
      phoneNumber: phoneNumber ?? this.phoneNumber,
      lastMessageSenderId: lastMessageSenderId ?? this.lastMessageSenderId,
      lastMessageStatus: lastMessageStatus ?? this.lastMessageStatus,
      lastMessageId: lastMessageId ?? this.lastMessageId,
      contactUserId: contactUserId ?? this.contactUserId,
      type: type ?? this.type,
      participants: participants ?? this.participants,
      admins: admins ?? this.admins,
      description: description ?? this.description,
    );
  }

  /// Parses a raw backend ChatRoom JSON object.
  /// The backend returns populated `participants` (array of User objects)
  /// and a populated `lastMessage` object (or null).
  /// The [currentUserPhone] is used to determine the "other" participant's
  /// name to display in the inbox tile.
  factory ChatSession.fromJson(
    Map<String, dynamic> json,
    String currentUserPhone,
  ) {
    final roomId = json['_id'] ?? json['id'] ?? json['roomId'] ?? '';
    final roomType = ChatRoomType.values.firstWhere(
      (e) => e.name == (json['type'] as String? ?? 'PRIVATE').toUpperCase(),
      orElse: () => ChatRoomType.PRIVATE,
    );

    List<String> rawParticipants = [];
    if (json['participants'] != null) {
      rawParticipants = (json['participants'] as List<dynamic>)
          .map((p) {
            if (p is String) return p;
            if (p is Map<String, dynamic>)
              return p['phoneNumber'] as String? ?? p['_id']?.toString() ?? '';
            return '';
          })
          .where((p) => p.isNotEmpty)
          .toList();
    }

    List<String> rawAdmins = [];
    if (json['admins'] != null) {
      rawAdmins = (json['admins'] as List<dynamic>)
          .map((admin) => admin as String)
          .toList();
    }

    // Resolve display name from the other participant in a PRIVATE room,
    // or use the group name for GROUP rooms.
    String displayName = json['name'] ?? '';
    String otherPhone = '';
    String otherId = '';
    String otherAvatar = '';
    bool otherIsOnline = false;
    final description = json['description'] ?? '';

    if (roomType == ChatRoomType.PRIVATE || displayName.isEmpty) {
      // Find the participant who is NOT the current user
      final other = (json['participants'] as List<dynamic>? ?? []).firstWhere(
        (p) => p is Map<String, dynamic>
            ? (p['phoneNumber'] ?? '') != currentUserPhone
            : false,
        orElse: () => <String, dynamic>{},
      );

      if (other is Map<String, dynamic> && other.isNotEmpty) {
        displayName = other['phoneNumber'] ?? 'Unknown';
        otherPhone = other['phoneNumber'] ?? '';
        if (roomType == ChatRoomType.PRIVATE) {
          otherId = other['_id']?.toString() ?? '';
        }
        otherAvatar = other['avatarUrl'] ?? '';
        otherIsOnline = other['isOnline'] == true;
      } else {
        displayName = 'Unknown';
      }
    } else if (roomType == ChatRoomType.GROUP) {
      displayName = json['name'] ?? 'Group Chat';
      otherAvatar = json['avatarUrl'] ?? '';
    }

    // Parse the nested lastMessage object
    String lastMsgText = '';
    DateTime lastMsgTime = DateTime.now();
    String lastMsgSender = '';
    String lastMsgId = '';
    MessageStatus lastMsgStatus = MessageStatus.pending;
    final lastMsg = json['lastMessage'];
    if (lastMsg is Map) {
      lastMsgText = lastMsg['content'] ?? '';
      lastMsgSender = lastMsg['senderId'] ?? '';
      lastMsgId = lastMsg['_id'] ?? lastMsg['id'] ?? '';
      if (lastMsg['status'] != null) {
        lastMsgStatus = MessageStatus.values.firstWhere(
          (e) => e.name == lastMsg['status'],
          orElse: () => MessageStatus.pending,
        );
      }
      lastMsgTime =
          DateTime.tryParse(
            lastMsg['createdAt'] ?? lastMsg['updatedAt'] ?? '',
          ) ??
          DateTime.now();
    } else if (lastMsg == null) {
      lastMsgText = '';
      lastMsgTime =
          DateTime.tryParse(json['updatedAt'] ?? json['createdAt'] ?? '') ??
          DateTime.now();
    }

    return ChatSession(
      id: roomId.toString(),
      name: displayName,
      lastMessage: lastMsgText,
      timestamp: lastMsgTime,
      avatarUrl: otherAvatar,
      isOnline: otherIsOnline,
      phoneNumber: otherPhone,
      contactUserId: otherId,
      lastMessageSenderId: lastMsgSender,
      lastMessageStatus: lastMsgStatus,
      lastMessageId: lastMsgId,
      type: roomType,
      participants: rawParticipants,
      admins: rawAdmins,
      description: description,
    );
  }

  // ── SQLite serialisation ──────────────────────────────────────────────────

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'name': name,
      'lastMessage': lastMessage,
      'timestamp': timestamp.toIso8601String(),
      'unreadCount': unreadCount,
      'isOnline': isOnline ? 1 : 0,
      'avatarUrl': avatarUrl,
      'phoneNumber': phoneNumber,
      'contactUserId': contactUserId,
      'lastMessageSenderId': lastMessageSenderId,
      'lastMessageStatus': lastMessageStatus.name,
      'lastMessageId': lastMessageId,
      'type': type.name, // Store enum as string
      'participants': jsonEncode(participants), // Convert list to JSON string
      'admins': jsonEncode(admins), // Convert list to JSON string
      'description': description,
    };
  }

  factory ChatSession.fromMap(Map<String, dynamic> map) {
    return ChatSession(
      id: map['id'] as String,
      name: map['name'] as String,
      lastMessage: map['lastMessage'] ?? '',
      timestamp: DateTime.tryParse(map['timestamp'] ?? '') ?? DateTime.now(),
      unreadCount: map['unreadCount'] as int? ?? 0,
      isOnline: (map['isOnline'] as int? ?? 0) == 1,
      avatarUrl: map['avatarUrl'] ?? '',
      phoneNumber: map['phoneNumber'] ?? '',
      contactUserId: map['contactUserId'] ?? '',
      lastMessageSenderId: map['lastMessageSenderId'] ?? '',
      lastMessageStatus: MessageStatus.values.firstWhere(
        (e) => e.name == (map['lastMessageStatus'] as String? ?? 'pending'),
        orElse: () => MessageStatus.pending,
      ),
      lastMessageId: map['lastMessageId'] as String? ?? '',
      type: ChatRoomType.values.firstWhere(
        (e) => e.name == (map['type'] as String? ?? 'PRIVATE').toUpperCase(),
        orElse: () => ChatRoomType.PRIVATE,
      ),
      participants: (jsonDecode(map['participants'] ?? '[]') as List)
          .cast<String>(),
      admins: (jsonDecode(map['admins'] ?? '[]') as List).cast<String>(),
      description: map['description'] ?? '',
    );
  }
}
