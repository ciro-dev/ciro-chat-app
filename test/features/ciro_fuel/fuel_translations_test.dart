import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

Map<String, String> _flatten(String prefix, Map<String, dynamic> map) {
  final out = <String, String>{};
  map.forEach((k, v) {
    final key = prefix.isEmpty ? k : '$prefix.$k';
    if (v is Map<String, dynamic>) {
      out.addAll(_flatten(key, v));
    } else {
      out[key] = v.toString();
    }
  });
  return out;
}

Map<String, String> _load(String lang) {
  final json =
      jsonDecode(File('assets/translations/$lang.json').readAsStringSync())
          as Map<String, dynamic>;
  return _flatten('', json['fuel'] as Map<String, dynamic>);
}

void main() {
  final en = _load('en');
  final ar = _load('ar');

  test('every fuel.* key exists in both languages', () {
    expect(
      en.keys.toSet().difference(ar.keys.toSet()),
      isEmpty,
      reason: 'keys only in en',
    );
    expect(
      ar.keys.toSet().difference(en.keys.toSet()),
      isEmpty,
      reason: 'keys only in ar',
    );
  });

  test('no fuel.* value is empty', () {
    expect(en.entries.where((e) => e.value.trim().isEmpty), isEmpty);
    expect(ar.entries.where((e) => e.value.trim().isEmpty), isEmpty);
  });

  test('placeholders match between languages', () {
    final ph = RegExp(r'\{(\w+)\}');
    for (final k in en.keys) {
      final a = ph.allMatches(en[k]!).map((m) => m.group(1)).toSet();
      final b = ph.allMatches(ar[k]!).map((m) => m.group(1)).toSet();
      expect(a, b, reason: 'placeholders differ for fuel.$k');
    }
  });

  test('every FuelErrorCode has an error text', () {
    final codes = [
      'offline',
      'tagNotLinked',
      'notAtStation',
      'stationInactive',
      'notDriverOfCar',
      'carIncomplete',
      'carBusy',
      'sessionExpired',
      'stepOutOfOrder',
      'imageRejected',
      'tankLevelTooHigh',
      'pricesUnavailable',
      'plateTaken',
      'tagTaken',
      'inviteExists',
      'invalidInput',
      'notFound',
      'forbidden',
      'checkoutEmailRequired',
      'checkoutProfileIncomplete',
      'checkoutUncertain',
      'checkoutUnavailable',
      'unknown',
    ];
    for (final c in codes) {
      expect(en.containsKey('errors.$c'), isTrue, reason: c);
    }
  });
}
