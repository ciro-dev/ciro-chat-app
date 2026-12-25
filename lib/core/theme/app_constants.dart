import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'app_colors.dart';

/// Design-token constants for layout, spacing, radius, elevation, and button styles.
class AppConstants {
  AppConstants._();

  // ── Network ───────────────────────────────────────────────────────────────

  static String get apiBaseUrl =>
      dotenv.maybeGet('API_URL') ??
      const String.fromEnvironment(
        'API_URL',
        defaultValue: 'https://api.ciro.app',
      );

  static String get liveKitWsUrl =>
      dotenv.maybeGet('LIVEKIT_WS_URL') ??
      const String.fromEnvironment(
        'LIVEKIT_WS_URL',
        defaultValue: 'wss://ciro-chat-qc2pe2cz.livekit.cloud',
      );

  /// Comma-separated URL prefixes the EdfaPay checkout redirects to when it
  /// finishes. Empty when unset.
  static List<String> get fuelCheckoutReturnUrlPrefixes {
    final raw = dotenv.maybeGet('EDFAPAY_RETURN_URL_PREFIXES') ?? '';
    return raw
        .split(',')
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList(growable: false);
  }

  /// Where people write for help, for reports and about their data. The texts of
  /// the terms and the privacy policy show it too.
  static const String supportEmail = 'support@ciro.app';

  /// The wallet, the allowance for children and Ciro Fuel. Off in version 1:
  /// holding money of customers needs a licence, and the server answers their
  /// addresses with 404 in production. On in the branch `dev`, which talks to
  /// the test server; `tool/build_release.sh` refuses to build with this
  /// default. Only tests change it.
  static bool moneyFeatures = const bool.fromEnvironment(
    'MONEY_FEATURES',
    defaultValue: true,
  );

  static const bool kDevTools = bool.fromEnvironment('ENABLE_DEV_TOOLS');

  /// Ciro Fuel: check each locked camera frame for a photo of a screen
  /// (FR-090, R47). Off until the lab set (T329) meets SC-018 and the owner
  /// can review a suspected session (T334–T337): its thresholds come from
  /// synthetic frames, and on the 2026-12-19 iPhone test a laptop screen
  /// passed. Build with `--dart-define=FUEL_PHOTO_CHECK=true` to try it.
  /// The Smart camera lab always runs it.
  static const bool kFuelPhotoCheck = bool.fromEnvironment('FUEL_PHOTO_CHECK');

  /// Ciro Fuel: read the needle fuel gauge on the dashboard-before step
  /// (FR-048, R48). Off until the lab set (T344) meets SC-019; build with
  /// `--dart-define=FUEL_GAUGE_READING=true` to switch it on. Off, the
  /// driver picks the gauge position as before (FR-045).
  static const bool kFuelGaugeReading = bool.fromEnvironment(
    'FUEL_GAUGE_READING',
  );

  /// Ciro Fuel: the dashboard steps are held on the phone's side, top to the
  /// left, so the whole cluster fits, with its outline drawn in the frame
  /// (R53). On unless built with `--dart-define=FUEL_SIDEWAYS_DASHBOARD=false`.
  static const bool kFuelSidewaysDashboard = bool.fromEnvironment(
    'FUEL_SIDEWAYS_DASHBOARD',
    defaultValue: true,
  );

  /// Ciro Fuel: the dashboard steps' camera runs at 1920 × 1080 instead of
  /// 1280 × 720, so small marks such as the gauge's E and F are 1.5 times
  /// taller (R51, R54). Off until T351 measures the cost on the reference
  /// phones; build with `--dart-define=FUEL_HD_DASHBOARD=true` to try it.
  static const bool kFuelHdDashboard = bool.fromEnvironment(
    'FUEL_HD_DASHBOARD',
  );

  /// Admin key of a test server, for the allowance simulator. Always empty in
  /// a release build: anyone can read the strings inside a published app.
  static const String devAdminApiKey = kReleaseMode
      ? ''
      : String.fromEnvironment('DEV_ADMIN_API_KEY');

  // ── Spacing ───────────────────────────────────────────────────────────────

  static const double spacingXs = 4.0;
  static const double spacingSm = 8.0;
  static const double spacingMd = 16.0;
  static const double spacingLg = 24.0;
  static const double spacingXl = 32.0;
  static const double spacingXxl = 48.0;

  /// Default horizontal screen margin
  static const double defaultScreenPadding = spacingMd;

  /// Padding inside cards and list tiles
  static const double innerPadding = spacingSm;

  // ── Border Radius ─────────────────────────────────────────────────────────

  /// Input fields, small chips
  static const double radiusSm = 8.0;

  /// Buttons, cards, dialogs
  static const double radiusMd = 12.0;

  /// Large cards, bottom sheets
  static const double radiusLg = 20.0;

  /// Pill / fully-rounded elements (FAB, primary buttons)
  static const double radiusPill = 999.0;

  // Keep legacy aliases so existing code doesn't break
  static double get defaultBorderRadius => radiusMd;
  static double get largeBorderRadius => radiusLg;
  static double get circularBorderRadius => radiusPill;

  // ── BorderRadius helpers ──────────────────────────────────────────────────

  static const BorderRadius defaultRadius = BorderRadius.all(
    Radius.circular(radiusMd),
  );
  static const BorderRadius pillRadius = BorderRadius.all(
    Radius.circular(radiusPill),
  );
  static const BorderRadius sheetRadius = BorderRadius.vertical(
    top: Radius.circular(radiusLg),
  );

  // ── Elevation ─────────────────────────────────────────────────────────────

  static const double elevationNone = 0;
  static const double elevationSm = 2;
  static const double elevationMd = 6;
  static const double elevationLg = 12;

  // ── Durations ─────────────────────────────────────────────────────────────

  static const Duration durationFast = Duration(milliseconds: 150);
  static const Duration durationNormal = Duration(milliseconds: 300);
  static const Duration durationSlow = Duration(milliseconds: 500);

  // ── Status Feature ────────────────────────────────────────────────────────

  static const double statusColorSwatchSize = 40.0;
  static const double waveformHeight = 50.0;
  static const double toolbarIconSize = 28.0;
  static const Duration statusMaxVideoDuration = Duration(seconds: 30);
  static const Duration statusMaxVoiceDuration = Duration(seconds: 30);

  // ── Button Styles ─────────────────────────────────────────────────────────

  /// Primary pill-shaped green button with subtle shadow
  static ButtonStyle get primaryButtonStyle => ElevatedButton.styleFrom(
    backgroundColor: AppColors.primary,
    foregroundColor: Colors.white,
    minimumSize: const Size.fromHeight(52),
    shape: const StadiumBorder(),
    elevation: elevationSm,
    shadowColor: AppColors.primary.withValues(alpha: 0.4),
    padding: const EdgeInsets.symmetric(horizontal: spacingLg),
  );

  /// Secondary outlined green button
  static ButtonStyle get outlineButtonStyle => OutlinedButton.styleFrom(
    foregroundColor: AppColors.primary,
    minimumSize: const Size.fromHeight(52),
    shape: const StadiumBorder(),
    side: const BorderSide(color: AppColors.primary, width: 1.5),
    padding: const EdgeInsets.symmetric(horizontal: spacingLg),
  );

  /// Danger / destructive pill button
  static ButtonStyle get dangerButtonStyle => ElevatedButton.styleFrom(
    backgroundColor: AppColors.error,
    foregroundColor: Colors.white,
    minimumSize: const Size.fromHeight(52),
    shape: const StadiumBorder(),
    elevation: elevationSm,
  );

  // ── Input Decoration ──────────────────────────────────────────────────────

  /// Shared green-outlined input decoration base
  static InputDecoration inputDecoration({
    String? hint,
    Widget? prefix,
    Widget? suffix,
  }) => InputDecoration(
    hintText: hint,
    prefixIcon: prefix,
    suffixIcon: suffix,
    filled: false,
    contentPadding: const EdgeInsets.symmetric(
      horizontal: spacingMd,
      vertical: spacingMd,
    ),
    border: OutlineInputBorder(
      borderRadius: defaultRadius,
      borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
    ),
    enabledBorder: OutlineInputBorder(
      borderRadius: defaultRadius,
      borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
    ),
    focusedBorder: OutlineInputBorder(
      borderRadius: defaultRadius,
      borderSide: const BorderSide(color: AppColors.primary, width: 2.0),
    ),
    errorBorder: OutlineInputBorder(
      borderRadius: defaultRadius,
      borderSide: const BorderSide(color: AppColors.error, width: 1.5),
    ),
  );

  // ── Box Shadows ───────────────────────────────────────────────────────────

  static List<BoxShadow> get cardShadow => [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.06),
      blurRadius: 12,
      offset: const Offset(0, 4),
    ),
  ];

  static List<BoxShadow> get buttonShadow => [
    BoxShadow(
      color: AppColors.primary.withValues(alpha: 0.35),
      blurRadius: 10,
      offset: const Offset(0, 4),
    ),
  ];
}
