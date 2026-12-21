import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../../domain/entities/money.dart';

/// Formats integer halalas as `1,234.50 SAR` / `1,234.50 ر.س` with exactly
/// two decimals. The whole part goes through the locale's grouping and the
/// fraction is appended as an integer, so no `double` ever touches money.
String formatMoney(
  Money money,
  String locale, {
  String? currency,
  bool signed = false,
}) {
  final pattern = NumberFormat.decimalPattern(locale);
  final whole = pattern.format(money.wholeRiyals);
  final fraction = pattern
      .format(money.fractionHalalas)
      .padLeft(2, pattern.format(0));
  final decimalSep = pattern.symbols.DECIMAL_SEP;
  final sign = money.isNegative ? '−' : (signed && money.isPositive ? '+' : '');
  final amount = '$sign$whole$decimalSep$fraction';
  return currency == null || currency.isEmpty ? amount : '$amount $currency';
}

class MoneyText extends StatelessWidget {
  final Money money;
  final TextStyle? style;
  final bool signed;
  final bool showCurrency;
  final TextAlign? textAlign;

  /// Text put in front of the amount (a `+` / `−` chosen by the caller).
  final String prefix;

  const MoneyText(
    this.money, {
    super.key,
    this.style,
    this.signed = false,
    this.showCurrency = true,
    this.textAlign,
    this.prefix = '',
  });

  @override
  Widget build(BuildContext context) {
    final text = formatMoney(
      money,
      context.locale.toString(),
      currency: showCurrency ? 'allowance.currency'.tr() : null,
      signed: signed,
    );
    return Text(
      '$prefix$text',
      style: style,
      textAlign: textAlign,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }
}
