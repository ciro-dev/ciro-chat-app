/// The log line for a socket event: its name and ids, never its content.
/// Payloads carry call tokens, messages, captions, names and phone numbers.
String describeSocketEvent(String event, Object? data) {
  if (data is! Map) return '[Socket] $event';
  final ids = {
    for (final key in _loggedKeys)
      if (data[key] != null) key: data[key],
  };
  return '[Socket] $event $ids';
}

const _loggedKeys = [
  'callId',
  'chatRoomId',
  'roomId',
  'clientMessageId',
  'clientMessageIds',
  'statusId',
  'speakerId',
  'reason',
];
