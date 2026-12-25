import 'dart:io';

import 'package:ciro_chat_app/core/network/socket_log.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('names the event and its ids', () {
    expect(
      describeSocketEvent('callEnded', {'callId': 'c1', 'reason': 'no_answer'}),
      '[Socket] callEnded {callId: c1, reason: no_answer}',
    );
    expect(describeSocketEvent('callError', null), '[Socket] callError');
  });

  test('leaves out tokens, texts, names and phone numbers', () {
    final line = describeSocketEvent('callAccepted', {
      'token': 'secret-token',
      'callerName': 'Sara',
      'callerId': '+966500000001',
      'content': 'private text',
    });

    expect(line, '[Socket] callAccepted {}');
  });

  test('the socket service prints no payload', () {
    final source = File(
      'lib/core/network/socket_service.dart',
    ).readAsStringSync();

    expect(
      RegExp(r'debugPrint\([^;]*\$data').firstMatch(source)?.group(0),
      isNull,
    );
  });
}
