import 'package:ciro_chat_app/features/chat/domain/entities/message.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const forward = [
    MessageStatus.pending,
    MessageStatus.sent,
    MessageStatus.delivered,
    MessageStatus.read,
  ];

  test('a status only moves forward', () {
    for (final (i, from) in forward.indexed) {
      for (final (j, to) in forward.indexed) {
        expect(from.canBecome(to), j > i, reason: '${from.name} → ${to.name}');
      }
    }
  });

  test('only a message that is not sent yet can fail', () {
    expect(MessageStatus.pending.canBecome(MessageStatus.error), isTrue);
    for (final from in [
      MessageStatus.sent,
      MessageStatus.delivered,
      MessageStatus.read,
      MessageStatus.error,
    ]) {
      expect(from.canBecome(MessageStatus.error), isFalse, reason: from.name);
    }
  });

  test('a failed message can be sent again', () {
    for (final to in forward) {
      expect(MessageStatus.error.canBecome(to), isTrue, reason: to.name);
    }
  });

  test('a message that was deleted for everyone comes deleted from the '
      'server', () {
    expect(Message.fromNetworkMap({'isDeleted': true}).isDeleted, isTrue);
    expect(Message.fromNetworkMap(const {}).isDeleted, isFalse);
  });
}
