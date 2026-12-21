import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'fuel_style.dart';

/// Fuel pages draw on a fixed light background, so their text, buttons and
/// cards must be light-themed whatever the app theme is (the app runs
/// `ThemeData.dark`, which would give Material widgets light text on white).
/// It also gives them the prototype's font, colors and button shapes
/// (design/screens.md §9.1).
class FuelPageText extends StatelessWidget {
  const FuelPageText({super.key, required this.child});

  final Widget child;

  static const _buttonShape = RoundedRectangleBorder(
    borderRadius: BorderRadius.all(Radius.circular(FuelRadius.button)),
  );

  static final ThemeData _light = _build();

  static ThemeData _build() {
    final scheme =
        ColorScheme.fromSeed(
          seedColor: FuelColors.primary,
          brightness: Brightness.light,
        ).copyWith(
          primary: FuelColors.primary,
          onPrimary: Colors.white,
          primaryContainer: FuelColors.primaryLight,
          onPrimaryContainer: FuelColors.primaryDark,
          secondary: FuelColors.primaryDark,
          onSecondary: Colors.white,
          secondaryContainer: FuelColors.primaryLight,
          onSecondaryContainer: FuelColors.primaryDark,
          surface: FuelColors.surface,
          onSurface: FuelColors.textPrimary,
          onSurfaceVariant: FuelColors.textSecondary,
          outline: FuelColors.border,
          outlineVariant: FuelColors.divider,
          error: FuelColors.error,
        );
    const label = FuelText.button;
    return ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
      fontFamily: FuelFont.family,
      colorScheme: scheme,
      scaffoldBackgroundColor: FuelColors.background,
      dividerTheme: const DividerThemeData(
        color: FuelColors.divider,
        thickness: 1,
        space: 1,
      ),
      progressIndicatorTheme: const ProgressIndicatorThemeData(
        color: FuelColors.primary,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: FuelColors.primary,
          foregroundColor: Colors.white,
          disabledBackgroundColor: FuelColors.primary.withValues(alpha: 0.35),
          disabledForegroundColor: Colors.white,
          minimumSize: const Size(64, FuelSizes.button),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          shape: _buttonShape,
          elevation: 0,
          textStyle: label,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: FuelColors.primary,
          backgroundColor: FuelColors.surface,
          minimumSize: const Size(64, FuelSizes.button),
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          side: const BorderSide(color: FuelColors.border),
          shape: _buttonShape,
          textStyle: label,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: FuelColors.primary,
          textStyle: label.copyWith(fontSize: 15, fontWeight: FontWeight.w600),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: FuelColors.surface,
        selectedColor: FuelColors.primaryLight,
        side: const BorderSide(color: FuelColors.border),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(FuelRadius.iconBox),
        ),
        labelStyle: const TextStyle(
          fontFamily: FuelFont.family,
          color: FuelColors.textPrimary,
        ),
        checkmarkColor: FuelColors.primary,
      ),
      cardTheme: CardThemeData(
        color: FuelColors.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(FuelRadius.card),
          side: const BorderSide(color: FuelColors.border),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: FuelColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(FuelRadius.card),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: FuelColors.surface,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(FuelRadius.iconBox),
          borderSide: const BorderSide(color: FuelColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(FuelRadius.iconBox),
          borderSide: const BorderSide(color: FuelColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(FuelRadius.iconBox),
          borderSide: const BorderSide(color: FuelColors.primary, width: 1.5),
        ),
      ),
      appBarTheme: fuelAppBarTheme,
    );
  }

  static const AppBarTheme fuelAppBarTheme = AppBarTheme(
    backgroundColor: FuelColors.background,
    foregroundColor: FuelColors.textPrimary,
    surfaceTintColor: Colors.transparent,
    elevation: 0,
    scrolledUnderElevation: 0,
    centerTitle: true,
    systemOverlayStyle: SystemUiOverlayStyle.dark,
    titleTextStyle: TextStyle(
      fontFamily: FuelFont.family,
      fontSize: 18,
      fontWeight: FontWeight.w700,
      color: FuelColors.textPrimary,
    ),
  );

  /// Arabic joins its letters, so any letter spacing breaks the words
  /// (design/screens.md §5.2). Material's button and label styles carry some.
  static ThemeData themeFor(Locale locale) {
    if (locale.languageCode != 'ar') return _light;
    TextStyle? flat(TextStyle? s) => s?.copyWith(letterSpacing: 0);
    final t = _light.textTheme;
    return _light.copyWith(
      textTheme: t.copyWith(
        displayLarge: flat(t.displayLarge),
        displayMedium: flat(t.displayMedium),
        displaySmall: flat(t.displaySmall),
        headlineLarge: flat(t.headlineLarge),
        headlineMedium: flat(t.headlineMedium),
        headlineSmall: flat(t.headlineSmall),
        titleLarge: flat(t.titleLarge),
        titleMedium: flat(t.titleMedium),
        titleSmall: flat(t.titleSmall),
        bodyLarge: flat(t.bodyLarge),
        bodyMedium: flat(t.bodyMedium),
        bodySmall: flat(t.bodySmall),
        labelLarge: flat(t.labelLarge),
        labelMedium: flat(t.labelMedium),
        labelSmall: flat(t.labelSmall),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Theme(
    data: themeFor(Localizations.localeOf(context)),
    child: DefaultTextStyle.merge(
      style: const TextStyle(
        fontFamily: FuelFont.family,
        color: FuelColors.textPrimary,
        letterSpacing: 0,
      ),
      child: child,
    ),
  );
}

/// The light app bar of Fuel pages. The page's Scaffold sits outside
/// [FuelPageText], so this one sets its own colors and font.
class FuelAppBar extends StatelessWidget implements PreferredSizeWidget {
  const FuelAppBar({
    super.key,
    this.title,
    this.leading,
    this.actions,
    this.bottom,
  });

  final Widget? title;
  final Widget? leading;
  final List<Widget>? actions;
  final PreferredSizeWidget? bottom;

  @override
  Size get preferredSize =>
      Size.fromHeight(kToolbarHeight + (bottom?.preferredSize.height ?? 0));

  @override
  Widget build(BuildContext context) {
    final theme = FuelPageText.themeFor(Localizations.localeOf(context));
    return Theme(
      data: theme,
      child: AppBar(
        title: title,
        leading: leading,
        actions: actions,
        bottom: bottom,
      ),
    );
  }
}
