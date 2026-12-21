import 'package:equatable/equatable.dart';

/// An amount of Saudi riyals held as integer halalas (1 SAR = 100 halalas).
/// Money never passes through a floating-point type (spec FR-020).
class Money extends Equatable implements Comparable<Money> {
  final int halalas;

  const Money(this.halalas);

  static const Money zero = Money(0);

  static final RegExp _pattern = RegExp(r'^\d{1,7}(\.\d{1,2})?$');

  static const Map<String, String> _digitMap = {
    '٠': '0',
    '١': '1',
    '٢': '2',
    '٣': '3',
    '٤': '4',
    '٥': '5',
    '٦': '6',
    '٧': '7',
    '٨': '8',
    '٩': '9',
    '۰': '0',
    '۱': '1',
    '۲': '2',
    '۳': '3',
    '۴': '4',
    '۵': '5',
    '۶': '6',
    '۷': '7',
    '۸': '8',
    '۹': '9',
    '٫': '.',
  };

  /// Parses a user-entered SAR amount such as `25`, `25.5` or `25.50`.
  /// Returns `null` for anything else, including more than 2 decimals.
  static Money? tryParse(String input) {
    final buffer = StringBuffer();
    for (final rune in input.trim().runes) {
      final ch = String.fromCharCode(rune);
      buffer.write(_digitMap[ch] ?? ch);
    }
    final normalized = buffer.toString();
    if (!_pattern.hasMatch(normalized)) return null;
    final parts = normalized.split('.');
    final whole = int.parse(parts[0]);
    final fraction = parts.length == 2
        ? int.parse(parts[1].padRight(2, '0'))
        : 0;
    return Money(whole * 100 + fraction);
  }

  bool get isZero => halalas == 0;
  bool get isPositive => halalas > 0;
  bool get isNegative => halalas < 0;

  int get wholeRiyals => halalas.abs() ~/ 100;
  int get fractionHalalas => halalas.abs() % 100;

  /// Plain `123.45` form for pre-filling input fields.
  String toInputString() {
    final sign = halalas < 0 ? '-' : '';
    return '$sign$wholeRiyals.${fractionHalalas.toString().padLeft(2, '0')}';
  }

  Money operator +(Money other) => Money(halalas + other.halalas);
  Money operator -(Money other) => Money(halalas - other.halalas);
  bool operator <(Money other) => halalas < other.halalas;
  bool operator <=(Money other) => halalas <= other.halalas;
  bool operator >(Money other) => halalas > other.halalas;
  bool operator >=(Money other) => halalas >= other.halalas;

  @override
  int compareTo(Money other) => halalas.compareTo(other.halalas);

  @override
  List<Object?> get props => [halalas];

  @override
  String toString() => 'Money(${toInputString()} SAR)';
}
