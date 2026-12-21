/// Integer units for the domain (research R20): SAR × 1000 per liter,
/// SAR × 100 for amounts, liters × 1000 as ml. Doubles exist only on the wire.
class FuelUnits {
  FuelUnits._();

  static int milliFromSar(num sar) => (sar * 1000).round();
  static int halalasFromSar(num sar) => (sar * 100).round();
  static int mlFromLiters(num liters) => (liters * 1000).round();

  static double sarFromMilli(int milli) => milli / 1000;
  static double sarFromHalalas(int halalas) => halalas / 100;
  static double litersFromMl(int ml) => ml / 1000;

  /// `38450` → `"38.45"`, `45000` → `"45"`, `38451` → `"38.451"`.
  static String litersToWire(int ml) => _trim(_fixed(ml, 1000, 3));

  /// `8960` → `"89.60"`. Always 2 decimals.
  static String halalasToWire(int halalas) => _fixed(halalas, 100, 2);

  /// `2330` → `"2.33"`. Callers check [isWholeHalalas] first.
  static String milliToWire(int milli) => _fixed(milli ~/ 10, 100, 2);

  /// A price or total is sendable only as a whole number of halalas (FR-043).
  static bool isWholeHalalas(int milli) => milli % 10 == 0;

  /// Tank level and other 3-decimal values.
  static String mlToWire3(int ml) => _fixed(ml, 1000, 3);

  static String _fixed(int value, int divisor, int decimals) {
    final negative = value < 0;
    final abs = value.abs();
    final whole = abs ~/ divisor;
    final frac = (abs % divisor).toString().padLeft(decimals, '0');
    return '${negative ? '-' : ''}$whole.$frac';
  }

  static String _trim(String s) {
    if (!s.contains('.')) return s;
    var out = s.replaceFirst(RegExp(r'0+$'), '');
    if (out.endsWith('.')) out = out.substring(0, out.length - 1);
    return out;
  }
}
