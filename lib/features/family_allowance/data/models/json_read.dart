import 'dart:convert';

import '../../domain/entities/money.dart';

/// Socket.IO delivers nested payloads as `Map<dynamic, dynamic>`, so every
/// nested map goes through an `is Map` check plus `Map.from` (constitution
/// IV-A). Never cast with `as Map<String, dynamic>`.
Map<String, dynamic>? readMap(dynamic value) =>
    value is Map ? Map<String, dynamic>.from(value) : null;

List<Map<String, dynamic>> readMapList(dynamic value) {
  if (value is! List) return const [];
  return value.whereType<Map>().map(Map<String, dynamic>.from).toList();
}

int readInt(dynamic value, [int fallback = 0]) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value) ?? fallback;
  return fallback;
}

int? readIntOrNull(dynamic value) => value == null ? null : readInt(value);

Money readMoney(dynamic value) => Money(readInt(value));

Money? readMoneyOrNull(dynamic value) =>
    value == null ? null : Money(readInt(value));

String readString(dynamic value, [String fallback = '']) =>
    value == null ? fallback : value.toString();

String? readStringOrNull(dynamic value) {
  if (value == null) return null;
  final s = value.toString();
  return s.isEmpty ? null : s;
}

bool readBool(dynamic value, [bool fallback = false]) {
  if (value is bool) return value;
  if (value is num) return value != 0;
  if (value is String) return value == 'true' || value == '1';
  return fallback;
}

DateTime? readDate(dynamic value) {
  if (value is DateTime) return value;
  if (value is int)
    return DateTime.fromMillisecondsSinceEpoch(value, isUtc: true);
  if (value is String && value.isNotEmpty) return DateTime.tryParse(value);
  return null;
}

String? writeDate(DateTime? value) => value?.toUtc().toIso8601String();

int? toMillis(DateTime? value) => value?.millisecondsSinceEpoch;

Map<String, dynamic>? decodeJsonMap(Object? value) {
  if (value is! String || value.isEmpty) return null;
  try {
    return readMap(jsonDecode(value));
  } catch (_) {
    return null;
  }
}
