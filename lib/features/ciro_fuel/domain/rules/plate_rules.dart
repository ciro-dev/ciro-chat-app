/// Which letters a KSA plate was typed with.
enum PlateScript { latin, arabic }

/// Why a plate was refused. Presentation shows `fuel.cars.plate_error.<name>`.
enum PlateError { empty, mixedScripts, invalid }

/// A checked plate: either [normalized] and [script], or an [error].
class PlateResult {
  const PlateResult.valid(String this.normalized, PlateScript this.script)
    : error = null;
  const PlateResult.invalid(PlateError this.error)
    : normalized = null,
      script = null;

  final String? normalized;
  final PlateScript? script;
  final PlateError? error;

  bool get isValid => error == null;
}

/// KSA plate rules (FR-062). They mirror the backend's `KSA_PLATE` regex; the
/// only extra is the mixed-script message.
class PlateRules {
  PlateRules._();

  static final RegExp _latin = RegExp(r'^[ABDEGHJKLNRSTUVXZ]{3}[0-9]{1,4}$');
  static final RegExp _arabic = RegExp(
    r'^[أابحدرسصطعقكلمنهوىي]{3}[0-9٠-٩]{1,4}$',
  );
  static final RegExp _latinLetter = RegExp(r'[A-Z]');
  static final RegExp _arabicLetter = RegExp(r'[ء-ي]');
  static final RegExp _arabicDigit = RegExp(r'[٠-٩]');

  /// Spaces removed, Latin upper-cased. Arabic-Indic digits become ASCII so
  /// the server and the plate list see one spelling of a number.
  static PlateResult validate(String input) {
    final cleaned = input.replaceAll(RegExp(r'\s+'), '').toUpperCase();
    if (cleaned.isEmpty) return const PlateResult.invalid(PlateError.empty);

    final hasLatin = _latinLetter.hasMatch(cleaned);
    final hasArabic = _arabicLetter.hasMatch(cleaned);
    if (hasLatin && (hasArabic || _arabicDigit.hasMatch(cleaned))) {
      return const PlateResult.invalid(PlateError.mixedScripts);
    }
    if (hasLatin && _latin.hasMatch(cleaned)) {
      return PlateResult.valid(cleaned, PlateScript.latin);
    }
    if (hasArabic && _arabic.hasMatch(cleaned)) {
      return PlateResult.valid(_asciiDigits(cleaned), PlateScript.arabic);
    }
    return const PlateResult.invalid(PlateError.invalid);
  }

  static String _asciiDigits(String s) => s.replaceAllMapped(
    _arabicDigit,
    (m) => (m[0]!.codeUnitAt(0) - 0x0660).toString(),
  );
}
