import 'dart:convert';
import 'dart:io';

import 'package:ciro_chat_app/features/family_allowance/presentation/widgets/allowance_error_text.dart';
import 'package:bloc_test/bloc_test.dart';
import 'package:easy_localization/easy_localization.dart' hide TextDirection;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Shared helpers for the T243 screen checks: every screen renders in English
/// and Arabic at 2x text on a narrow phone, shows no untranslated key, shows
/// no raw backend text, and mirrors direction-bearing icons in RTL.
const kLocales = [Locale('en'), Locale('ar')];

Future<void> initUiTests() async {
  SharedPreferences.setMockInitialValues({});
  TestWidgetsFlutterBinding.ensureInitialized();
  await EasyLocalization.ensureInitialized();
}

Map<String, dynamic>? _en;
Map<String, dynamic>? _ar;

/// The real translation for [key] (dotted path under the JSON root), so a test
/// asserts the localized text without hard-coding copy.
String tr(Locale locale, String key, {Map<String, String> args = const {}}) {
  _en ??=
      jsonDecode(File('assets/translations/en.json').readAsStringSync())
          as Map<String, dynamic>;
  _ar ??=
      jsonDecode(File('assets/translations/ar.json').readAsStringSync())
          as Map<String, dynamic>;
  dynamic node = locale.languageCode == 'ar' ? _ar : _en;
  for (final part in key.split('.')) {
    node = (node as Map<String, dynamic>)[part];
  }
  var text = node as String;
  args.forEach((k, v) => text = text.replaceAll('{$k}', v));
  return text;
}

String errorText(Locale locale, String code) =>
    tr(locale, allowanceErrorKey(code));

/// Pumps [page] with real localization. [extraRoutes] lets a test see where a
/// tap navigated. Not `pumpAndSettle`: spinners never settle.
Future<void> pumpUi(
  WidgetTester tester,
  Widget page, {
  List<BlocProvider> providers = const [],
  Locale locale = const Locale('en'),
  double textScale = 1.0,
  double width = 360,
  double height = 1400,
  Map<String, WidgetBuilder> extraRoutes = const {},
  bool scaffold = false,
}) async {
  tester.view.physicalSize = Size(width, height);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  final home = scaffold ? Scaffold(body: page) : page;
  final router = GoRouter(
    routes: [
      GoRoute(
        path: '/',
        builder: (_, __) => providers.isEmpty
            ? home
            : MultiBlocProvider(providers: providers, child: home),
      ),
      for (final entry in extraRoutes.entries)
        GoRoute(
          path: entry.key,
          builder: (context, __) => entry.value(context),
        ),
    ],
  );
  await tester.runAsync(() async {
    await tester.pumpWidget(
      EasyLocalization(
        supportedLocales: const [Locale('en'), Locale('ar')],
        path: 'assets/translations',
        fallbackLocale: const Locale('en'),
        startLocale: locale,
        child: Builder(
          builder: (context) => MaterialApp.router(
            routerConfig: router,
            locale: context.locale,
            supportedLocales: context.supportedLocales,
            localizationsDelegates: context.localizationDelegates,
            builder: (context, app) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(textScale)),
              child: app!,
            ),
          ),
        ),
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 300));
  });
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
}

/// Gives a `MockCubit` its [state] (and no further emissions).
T stub<T extends BlocBase<S>, S>(T cubit, S state) {
  whenListen(cubit, const Stream<Never>.empty(), initialState: state);
  return cubit;
}

/// A raw translation key on screen means a missing string.
void expectNoRawKeys(WidgetTester tester) {
  final raw = find.byWidgetPredicate(
    (w) =>
        w is Text &&
        ((w.data ?? '').startsWith('allowance.') ||
            (w.data ?? '').startsWith('wallet.')),
  );
  expect(
    raw,
    findsNothing,
    reason:
        'untranslated: ${tester.widgetList<Text>(raw).map((t) => t.data).toList()}',
  );
}

/// No layout overflow (and no other framework exception) while rendering.
void expectNoOverflow(WidgetTester tester) {
  expect(tester.takeException(), isNull);
}

/// In Arabic the screen lays out right-to-left; in English left-to-right.
void expectDirection(WidgetTester tester, Locale locale, {Finder? within}) {
  final finder = within ?? find.byType(Scaffold).first;
  final direction = Directionality.of(tester.element(finder));
  expect(
    direction,
    locale.languageCode == 'ar' ? TextDirection.rtl : TextDirection.ltr,
  );
}

/// Code points of icons whose arrow or shape points a direction. Each must
/// mirror in RTL, i.e. be a Material icon with `matchTextDirection` (or an
/// `Icon` that sets it). Compared by code point so a non-mirroring copy of the
/// same glyph is still caught.
final Set<int> _directionalCodePoints = {
  Icons.chevron_left.codePoint,
  Icons.chevron_right.codePoint,
  Icons.arrow_back.codePoint,
  Icons.arrow_forward.codePoint,
  Icons.arrow_back_ios.codePoint,
  Icons.arrow_forward_ios.codePoint,
  Icons.arrow_left.codePoint,
  Icons.arrow_right.codePoint,
  Icons.arrow_right_alt.codePoint,
  Icons.keyboard_arrow_left.codePoint,
  Icons.keyboard_arrow_right.codePoint,
  Icons.navigate_next.codePoint,
  Icons.navigate_before.codePoint,
  Icons.undo.codePoint,
  Icons.redo.codePoint,
  Icons.keyboard_return.codePoint,
  Icons.backspace.codePoint,
  Icons.backspace_outlined.codePoint,
  Icons.send.codePoint,
  Icons.reply.codePoint,
};

/// Every direction-bearing icon on screen mirrors in RTL.
void expectDirectionalIconsMirror(WidgetTester tester) {
  final icons = tester.widgetList<Icon>(find.byType(Icon));
  for (final icon in icons) {
    final data = icon.icon;
    if (data == null || !_directionalCodePoints.contains(data.codePoint))
      continue;
    expect(
      data.matchTextDirection || icon.textDirection != null,
      isTrue,
      reason:
          'a direction-bearing icon (U+${data.codePoint.toRadixString(16)}) does not mirror in RTL',
    );
  }
}

/// No text on screen contains [raw] (a backend message that must never be shown).
void expectNoRawMessage(WidgetTester tester, String raw) {
  final hits = find.byWidgetPredicate(
    (w) =>
        (w is Text &&
            (w.data ?? w.textSpan?.toPlainText() ?? '').contains(raw)) ||
        (w is RichText && w.text.toPlainText().contains(raw)),
  );
  expect(hits, findsNothing, reason: 'raw backend text leaked to the UI');
  expect(find.textContaining(raw), findsNothing);
}

/// The common bundle for a screen at [locale] and 2x text.
void expectHealthyScreen(WidgetTester tester, Locale locale) {
  expectNoOverflow(tester);
  expectNoRawKeys(tester);
  expectDirection(tester, locale);
  expectDirectionalIconsMirror(tester);
}
