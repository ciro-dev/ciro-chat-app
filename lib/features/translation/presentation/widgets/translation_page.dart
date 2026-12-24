import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_colors.dart';

const _font = 'Cairo';

/// The look shared by the translation screens: Buy minutes and Talk and
/// translate. It is light whatever the app's theme is.
class TranslationPage extends StatelessWidget {
  const TranslationPage({
    super.key,
    this.title,
    this.actions,
    required this.body,
  });

  /// No app bar without a title.
  final String? title;
  final List<Widget>? actions;
  final Widget body;

  /// Text that is not a title.
  static const bodyText = Color(0xFF424242);

  // Arabic joins its letters, so any letter spacing breaks the words.
  static const _button = TextStyle(
    fontFamily: _font,
    fontSize: 17,
    fontWeight: FontWeight.w700,
    letterSpacing: 0,
  );

  static final ThemeData theme = ThemeData(
    useMaterial3: true,
    brightness: Brightness.light,
    fontFamily: _font,
    colorScheme:
        ColorScheme.fromSeed(
          seedColor: AppColors.primaryDark,
          brightness: Brightness.light,
        ).copyWith(
          primary: AppColors.primaryDark,
          onPrimary: Colors.white,
          surface: AppColors.surface,
          onSurface: AppColors.textPrimary,
        ),
    scaffoldBackgroundColor: AppColors.background,
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.background,
      foregroundColor: AppColors.textPrimary,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleSpacing: 4,
      systemOverlayStyle: SystemUiOverlayStyle.dark,
      titleTextStyle: TextStyle(
        fontFamily: _font,
        fontSize: 20,
        fontWeight: FontWeight.w700,
        letterSpacing: 0,
        color: AppColors.textPrimary,
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(54),
        shape: const StadiumBorder(),
        textStyle: _button,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(54),
        shape: const StadiumBorder(),
        side: const BorderSide(color: AppColors.border),
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.textPrimary,
        textStyle: _button,
      ),
    ),
  );

  /// Text styled for a sheet that opens over a [TranslationPage].
  static Widget themed(Widget child) => Theme(
    data: theme,
    child: DefaultTextStyle.merge(
      style: const TextStyle(
        fontFamily: _font,
        color: AppColors.textPrimary,
        letterSpacing: 0,
      ),
      child: child,
    ),
  );

  @override
  Widget build(BuildContext context) => Theme(
    data: theme,
    child: Scaffold(
      appBar: title == null
          ? null
          : AppBar(title: Text(title!), actions: actions),
      body: themed(SafeArea(child: body)),
    ),
  );
}
