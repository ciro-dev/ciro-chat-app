/// How liters are shown (FR-004, data-model §4). Never rounded.
class LitersDisplay {
  const LitersDisplay._();

  /// A value read from the pump keeps its own [decimals]: `38.45` stays
  /// `38.45`, `30.000` stays `30.000`. A value from the server (no decimals
  /// known) shows 3 decimals when `ml % 10 != 0`, otherwise 2.
  static String format(int ml, {int? decimals}) {
    final d = decimals ?? (ml % 10 != 0 ? 3 : 2);
    final whole = ml ~/ 1000;
    final frac = (ml % 1000).toString().padLeft(3, '0');
    if (d >= 3) return '$whole.$frac';
    if (d == 2) return '$whole.${frac.substring(0, 2)}';
    if (d == 1) return '$whole.${frac.substring(0, 1)}';
    return '$whole';
  }
}
