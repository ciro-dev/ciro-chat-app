import 'package:flutter/material.dart';

/// Ciro Fuel's palette, from the design team's prototype
/// (specs/027-ciro-fuel/design/screens.md §9.1, research R34). Member names
/// match `AppColors` so Fuel widgets read the same way; only Fuel screens use
/// it. Error, warning and info keep the §8.1 values: the prototype draws no
/// error states.
abstract final class FuelColors {
  static const Color primary = Color(0xFF116A51);
  static const Color primaryDark = Color(0xFF0A4E3C);
  static const Color primaryLight = Color(0xFFE3F1EC);

  /// A camera field that has locked, and the labels on a locked photo.
  static const Color detect = Color(0xFF22C55E);

  /// The border of a detection box on the locked photo (PU-032).
  static const Color detectBorder = Color(0xFF4ADE80);

  static const Color background = Color(0xFFF6F8F8);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceVariant = Color(0xFFEEF2F5);

  static const Color textPrimary = Color(0xFF1E293B);
  static const Color textSecondary = Color(0xFF9E9E9E);

  /// Lines inside cards.
  static const Color divider = Color(0xFFF5F5F5);

  /// Card, tile and outlined button borders.
  static const Color border = Color(0xFFEEEEEE);

  static const Color error = Color(0xFFD64545);
  static const Color errorLight = Color(0xFFFDECEC);
  static const Color success = primary;
  static const Color warning = Color(0xFFB26A00);
  static const Color warningLight = Color(0xFFFFF4E0);
  static const Color info = Color(0xFF2B6CB0);

  /// The dark camera screens.
  static const Color camera = Color(0xFF0A1411);

  /// Instruction pills on the camera: black 45 %, border white 12 %.
  static const Color cameraPill = Color(0x73000000);
  static const Color cameraPillBorder = Color(0x1FFFFFFF);

  /// Round camera buttons: white 18 %, border white 22 %.
  static const Color cameraButton = Color(0x2EFFFFFF);
  static const Color cameraButtonBorder = Color(0x38FFFFFF);

  /// Field chips on the camera: black 55 %, border white 15 %. A locked chip
  /// is [detect].
  static const Color cameraChip = Color(0x8C000000);
  static const Color cameraChipBorder = Color(0x26FFFFFF);

  /// The static bank card on the receipt (PU-081), and nowhere else.
  static const Color receiptCard = Color(0xFF004CB7);

  /// The vehicle card on the start screen. The prototype runs left to right
  /// in both languages, so the gradient keeps its fixed corners.
  static const LinearGradient hero = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [Color(0xFF1E8465), Color(0xFF116A51), Color(0xFF0A4E3C)],
  );

  /// The wallet card on the owner home. Its glows and slash are painted on
  /// top (`WalletCardBackgroundPainter`).
  static const LinearGradient wallet = LinearGradient(
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
    colors: [Color(0xFF0A4A4B), Color(0xFF0B3C47), Color(0xFF072B36)],
  );

  static const List<BoxShadow> cardShadow = [
    BoxShadow(color: Color(0x0A000000), blurRadius: 16, offset: Offset(0, 4)),
  ];

  /// The vehicle card: [primary] at 28 %.
  static const List<BoxShadow> heroShadow = [
    BoxShadow(color: Color(0x47116A51), blurRadius: 20, offset: Offset(0, 10)),
  ];

  /// The wallet card: `#072B36` at 25 %.
  static const List<BoxShadow> walletShadow = [
    BoxShadow(color: Color(0x40072B36), blurRadius: 18, offset: Offset(0, 8)),
  ];

  /// The receipt's bank card: [receiptCard] at 28 %.
  static const List<BoxShadow> receiptShadow = [
    BoxShadow(color: Color(0x47004CB7), blurRadius: 20, offset: Offset(0, 10)),
  ];

  /// Header buttons: black 4 %.
  static const List<BoxShadow> headerButtonShadow = [
    BoxShadow(color: Color(0x0A000000), blurRadius: 10, offset: Offset(0, 2)),
  ];
}

/// Corner radii of the prototype (design §9.1).
abstract final class FuelRadius {
  static const double card = 22;

  /// List tiles and the Material card theme; the same as [card].
  static const double tile = 22;
  static const double vehicle = 26;

  /// Bottom sheets and the wallet card.
  static const double sheet = 28;
  static const double button = 18;

  /// The step 1 and step 4 review buttons.
  static const double reviewButton = 16;
  static const double headerButton = 14;

  /// Inputs, gauge positions and the larger icon boxes.
  static const double iconBox = 16;

  /// The 40 px icon box of a data row.
  static const double rowIcon = 12;
  static const double pill = 50;
}

/// Fixed heights and paddings of the prototype (design §9.1).
abstract final class FuelSizes {
  static const double button = 56;
  static const double reviewPrimary = 54;
  static const double reviewSecondary = 52;
  static const double headerButton = 44;
  static const double cameraButton = 46;
  static const double rowIcon = 40;

  static const EdgeInsets page = EdgeInsets.symmetric(
    horizontal: 18,
    vertical: 14,
  );

  /// The bar that holds a page's main button.
  static const EdgeInsets bottomBar = EdgeInsets.fromLTRB(18, 8, 18, 18);
}

/// Frosted camera buttons (`BackdropFilter`, research R36). Turned off if the
/// blur makes a mid-range Android phone miss SC-006's frame time (T317).
const bool kFuelFrostedCamera = true;

/// The Cairo font, bundled in `assets/fonts/cairo/` (never fetched).
abstract final class FuelFont {
  static const String family = 'Cairo';
}

/// The prototype's type scale (design §9.1), in Cairo.
abstract final class FuelText {
  static const TextStyle pageTitle = TextStyle(
    fontFamily: FuelFont.family,
    fontSize: 18,
    fontWeight: FontWeight.w700,
    color: FuelColors.textPrimary,
  );

  static const TextStyle receiptTitle = TextStyle(
    fontFamily: FuelFont.family,
    fontSize: 18,
    fontWeight: FontWeight.w800,
    color: FuelColors.textPrimary,
  );

  /// The step label under a page title.
  static const TextStyle stepSubtitle = TextStyle(
    fontFamily: FuelFont.family,
    fontSize: 12.5,
    fontWeight: FontWeight.w500,
    color: FuelColors.textSecondary,
  );

  /// The "Ask for" title on the fueling screen.
  static const TextStyle askTitle = TextStyle(
    fontFamily: FuelFont.family,
    fontSize: 22,
    fontWeight: FontWeight.w800,
    color: FuelColors.textPrimary,
  );

  static const TextStyle sectionTitle = TextStyle(
    fontFamily: FuelFont.family,
    fontSize: 18,
    fontWeight: FontWeight.w700,
    color: FuelColors.textPrimary,
  );

  static const TextStyle body = TextStyle(
    fontFamily: FuelFont.family,
    fontSize: 13.5,
    fontWeight: FontWeight.w500,
    height: 1.6,
    color: FuelColors.textSecondary,
  );

  static const TextStyle button = TextStyle(
    fontFamily: FuelFont.family,
    fontSize: 16.5,
    fontWeight: FontWeight.w700,
  );

  static const TextStyle rowLabel = TextStyle(
    fontFamily: FuelFont.family,
    fontSize: 13,
    fontWeight: FontWeight.w500,
    color: FuelColors.textSecondary,
  );

  static const TextStyle rowValue = TextStyle(
    fontFamily: FuelFont.family,
    fontSize: 14,
    fontWeight: FontWeight.w700,
    color: FuelColors.textPrimary,
  );

  static const TextStyle chip = TextStyle(
    fontFamily: FuelFont.family,
    fontSize: 12,
    fontWeight: FontWeight.w600,
    color: Colors.white,
  );
}

/// A white rounded card with a light border, the base of most Fuel cards.
BoxDecoration fuelCardDecoration({
  double radius = FuelRadius.card,
  bool shadow = false,
  Color color = FuelColors.surface,
}) => BoxDecoration(
  color: color,
  borderRadius: BorderRadius.circular(radius),
  border: Border.all(color: FuelColors.border),
  boxShadow: shadow ? FuelColors.cardShadow : null,
);
