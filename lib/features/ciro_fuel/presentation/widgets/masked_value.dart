import 'package:flutter/material.dart';

/// A figure that the eye button can hide, as the prototype's
/// `masked_balance_text.dart` (PU-092): masked, it shows four stars and the
/// [unit] only, and the figure itself is never built into the tree.
class MaskedValue extends StatelessWidget {
  const MaskedValue({
    super.key,
    required this.text,
    required this.unit,
    required this.masked,
    this.style,
    this.unitStyle,
  });

  static const String stars = '****';

  /// The formatted figure, without its unit.
  final String text;

  /// The currency or unit, shown even when masked. Empty shows none.
  final String unit;
  final bool masked;
  final TextStyle? style;

  /// Defaults to [style].
  final TextStyle? unitStyle;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: masked ? stars : text, style: style),
          if (unit.isNotEmpty)
            TextSpan(text: ' $unit', style: unitStyle ?? style),
        ],
      ),
    );
  }
}
