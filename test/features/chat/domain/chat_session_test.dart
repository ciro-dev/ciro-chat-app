import 'package:ciro_chat_app/features/chat/domain/entities/chat_session.dart';
import 'package:flutter_test/flutter_test.dart';

/// The members as the server sends them with a chat.
const _members = <Map<String, dynamic>>[
  {'_id': 'my-id', 'name': 'Anna', 'phoneNumber': '+966500000000'},
  {'_id': 'badr-id', 'name': 'Badr', 'phoneNumber': '+966500000001'},
];

void main() {
  test('a private chat has the user id of the other person', () {
    final chat = ChatSession.fromJson(const {
      '_id': 'room',
      'type': 'PRIVATE',
      'participants': _members,
    }, '+966500000000');

    expect(chat.contactUserId, 'badr-id');
    expect(chat.phoneNumber, '+966500000001');
  });

  test('a group has none', () {
    final chat = ChatSession.fromJson(const {
      '_id': 'room',
      'type': 'GROUP',
      'name': 'Trip',
      'participants': _members,
    }, '+966500000000');

    expect(chat.contactUserId, isEmpty);
    expect(chat.participants, ['+966500000000', '+966500000001']);
  });
}
