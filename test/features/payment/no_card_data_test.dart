import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The app never asks for a card number itself: cards are typed only on the
/// payment provider's own page. Checked on the source, because a card form
/// that no screen opens today is still one route away from a user.
void main() {
  final files = Directory('lib')
      .listSync(recursive: true)
      .whereType<File>()
      .where((f) => f.path.endsWith('.dart'))
      .toList();

  List<String> offenders(RegExp pattern) => [
    for (final f in files)
      if (pattern.hasMatch(f.readAsStringSync())) f.path,
  ];

  test('the app source is found', () => expect(files, isNotEmpty));

  test('no code reads a card number or a CVV', () {
    expect(
      offenders(RegExp(r'cvv|cvc|card_?number', caseSensitive: false)),
      isEmpty,
    );
  });

  test('nothing calls the deleted /payment/charge route', () {
    expect(offenders(RegExp('payment/charge')), isEmpty);
  });

  test('the card and wallet-pay packages are gone', () {
    expect(offenders(RegExp('package:(pay|flutter_credit_card)/')), isEmpty);
    expect(
      File('pubspec.yaml').readAsStringSync(),
      isNot(
        matches(RegExp(r'^\s+(pay|flutter_credit_card):', multiLine: true)),
      ),
    );
  });

  test('the texts have no card form', () {
    for (final code in ['en', 'ar']) {
      expect(
        File('assets/translations/$code.json').readAsStringSync(),
        isNot(matches(RegExp('"(cvv|card_number)"'))),
        reason: code,
      );
    }
  });
}
