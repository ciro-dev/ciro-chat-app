import 'package:country_picker/country_picker.dart';

/// The international form of [typed] (`+966501234567`), the only one the
/// server knows, or `null` when it is not a full number. A number typed
/// without a country code gets [countryCode] (`966`).
String? internationalNumber(String typed, {String? countryCode}) {
  var number = typed
      // Also dots, slashes, and the marks for the direction of text, which
      // numbers in an address book often have.
      .replaceAll(
        RegExp(r'[\s()./\u200e\u200f\u202a-\u202e\u2066-\u2069-]'),
        '',
      )
      .replaceAllMapped(
        RegExp('[٠-٩]'),
        (m) => '${m[0]!.codeUnitAt(0) - '٠'.codeUnitAt(0)}',
      );
  if (number.startsWith('00')) number = '+${number.substring(2)}';
  if (!number.startsWith('+')) {
    if (countryCode == null) return null;
    // A national number has at most 10 digits, so a longer one that starts
    // with the country code already includes it.
    number = number.startsWith(countryCode) && number.length > 10
        ? '+$number'
        : '+$countryCode${number.replaceFirst(RegExp('^0'), '')}';
  }
  return RegExp(r'^\+[1-9]\d{7,14}$').hasMatch(number) ? number : null;
}

/// The country code at the start of an international [phone]: `966`.
String? countryCodeOf(String phone) {
  if (!phone.startsWith('+')) return null;
  // The +1 countries share one numbering plan; the list has some as "1684".
  if (phone.startsWith('+1')) return '1';
  final digits = phone.substring(1);
  String? longest;
  for (final country in CountryService().getAll()) {
    final code = country.phoneCode;
    if (digits.startsWith(code) && code.length > (longest?.length ?? 0)) {
      longest = code;
    }
  }
  return longest;
}
