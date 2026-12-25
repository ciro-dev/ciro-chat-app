import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/core/di/injection.dart';
import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/core/routing/app_links.dart';
import 'package:ciro_chat_app/core/routing/app_router.dart';
import 'package:ciro_chat_app/core/routing/go_router_refresh_stream.dart';
import 'package:ciro_chat_app/core/theme/app_constants.dart';
import 'package:ciro_chat_app/features/auth/presentation/bloc/auth_cubit.dart';
import 'package:ciro_chat_app/features/chat/presentation/bloc/chat_cubit.dart';
import 'package:ciro_chat_app/features/profile/domain/repositories/profile_repository.dart';
import 'package:ciro_chat_app/features/profile/presentation/bloc/ciro_id_lookup_cubit.dart';
import 'package:ciro_chat_app/features/reels/reels_constants.dart';
import 'package:ciro_chat_app/features/splash/presentation/pages/splash_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart' show Left;
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';

class _Auth extends MockCubit<AuthState> implements AuthCubit {}

class _Profiles extends Mock implements ProfileRepository {}

class _Chat extends MockCubit<ChatState> implements ChatCubit {}

/// Stands in for [AuthCubit]: the tests move it from state to state.
class _AuthSteps extends Cubit<AuthState> {
  _AuthSteps() : super(const AuthInitial());

  void to(AuthState state) => emit(state);
}

const _profile = '/u/ali/3f9a2b7c1d';
const _reel = '/reels/reel-1';
const _loggedIn = Authenticated();
const _loggedOut = Unauthenticated();

void main() {
  group('authRedirect', () {
    String? go(AuthState state, String uri) =>
        authRedirect(state, Uri.parse(uri));

    test('the wallet and its pages open only with the money features', () {
      AppConstants.moneyFeatures = false;
      addTearDown(() => AppConstants.moneyFeatures = true);
      for (final page in ['/wallet', '/wallet/fuel', '/wallet/children/c1']) {
        expect(go(_loggedIn, page), AppRouterName.home);
      }
      AppConstants.moneyFeatures = true;
      expect(go(_loggedIn, '/wallet/fuel'), null);
    });

    test('a link waits for the splash when it starts the app', () {
      for (final link in [_profile, _reel]) {
        final splash = go(const AuthInitial(), 'https://ciro.app$link')!;
        expect(Uri.parse(splash).path, AppRouterName.splash);
        expect(linkTargetOf(Uri.parse(splash)), link);
      }
    });

    test('nothing else moves before the first auth check', () {
      for (final location in ['/splash', '/home', '/voice_call']) {
        expect(go(const AuthInitial(), location), isNull);
        expect(go(const AuthLoading(), location), isNull);
      }
      expect(go(const AuthLoading(), _profile), isNull);
    });

    test('logged out, a link is kept for after the login', () {
      for (final state in [_loggedOut, const AuthError(ServerFailure('x'))]) {
        final auth = go(state, 'https://ciro.app$_profile')!;
        expect(Uri.parse(auth).path, AppRouterName.auth);
        expect(go(state, auth), isNull);
        expect(go(_loggedIn, auth), _profile);
      }
      expect(go(_loggedOut, '/wallet'), '/auth');
    });

    test('a query of the link survives', () {
      final auth = go(_loggedOut, '$_reel?from=a&b=c')!;
      expect(go(_loggedIn, auth), '$_reel?from=a&b=c');
    });

    test('any other target is dropped', () {
      for (final target in [
        '/wallet',
        'https://example.com',
        '/u/../wallet',
        '%2Fwallet',
        '',
      ]) {
        expect(
          go(_loggedIn, '/auth?redirect=${Uri.encodeComponent(target)}'),
          AppRouterName.profileInfo,
          reason: target,
        );
      }
      // Only the path is used, never the host.
      expect(
        go(_loggedIn, '/auth?redirect=https%3A%2F%2Fexample.com%2Fu%2Fa%2Fb'),
        '/u/a/b',
      );
    });

    test('logged in, only the auth pages are left', () {
      expect(go(_loggedIn, '/auth'), AppRouterName.profileInfo);
      expect(go(_loggedIn, '/auth/verify'), AppRouterName.profileInfo);
      expect(go(_loggedIn, _profile), isNull);
      expect(go(_loggedIn, '/splash'), isNull);
    });
  });

  test('a shared reel is on the app domain', () {
    dotenv.loadFromString(envString: '', isOptional: true);
    expect(ReelsConstants.deepLinkBase, 'https://ciro.app/reels/');
  });

  group('in the router', () {
    late _AuthSteps auth;
    late GoRouter router;

    Future<void> start(WidgetTester tester, String location) async {
      auth = _AuthSteps();
      addTearDown(auth.close);
      Widget page(BuildContext context, GoRouterState state) =>
          Scaffold(body: Text('at ${state.uri.path}'));
      final refresh = GoRouterRefreshStream(auth.stream);
      addTearDown(refresh.dispose);
      router = GoRouter(
        initialLocation: location,
        refreshListenable: refresh,
        redirect: (_, state) async => authRedirect(auth.state, state.uri),
        routes: [
          GoRoute(
            path: AppRouterName.auth,
            builder: page,
            routes: [GoRoute(path: AppRouterName.verify, builder: page)],
          ),
          for (final path in [
            AppRouterName.splash,
            AppRouterName.home,
            AppRouterName.profileInfo,
            AppRouterName.profileLink,
            AppRouterName.reelDeepLink,
          ])
            GoRoute(path: path, builder: page),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
    }

    for (final link in [_profile, _reel]) {
      testWidgets('login with a code goes on to $link', (tester) async {
        await start(tester, AppRouterName.home);
        auth.to(_loggedOut);
        await tester.pumpAndSettle();
        expect(find.text('at /auth'), findsOneWidget);

        // The system hands an https link over with its host.
        router.go('https://ciro.app$link');
        await tester.pumpAndSettle();
        expect(find.text('at /auth'), findsOneWidget);

        // What the login screens do: send the code, then check it.
        auth.to(const AuthLoading());
        auth.to(_loggedOut);
        await tester.pumpAndSettle();
        router.push('/auth/verify');
        await tester.pumpAndSettle();
        expect(find.text('at /auth/verify'), findsOneWidget);
        auth.to(const AuthLoading());
        await tester.pumpAndSettle();
        auth.to(_loggedIn);
        await tester.pumpAndSettle();
        expect(find.text('at $link'), findsOneWidget);
      });
    }
  });

  testWidgets('a second link replaces the first one on screen', (tester) async {
    final repository = _Profiles();
    final auth = _Auth();
    whenListen(auth, const Stream<AuthState>.empty(), initialState: _loggedIn);
    getIt
      ..registerSingleton<AuthCubit>(auth)
      ..registerFactory(() => CiroIdLookupCubit(repository));
    addTearDown(getIt.reset);
    when(
      () => repository.findByProfileLink(any(), any()),
    ).thenAnswer((_) async => const Left(ServerFailure('x', statusCode: 404)));

    final route = appRouter.configuration.routes
        .whereType<GoRoute>()
        .singleWhere((route) => route.path == AppRouterName.profileLink);
    final router = GoRouter(initialLocation: _profile, routes: [route]);
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    await tester.pumpAndSettle();
    router.go('/u/mona/00000000aa');
    await tester.pumpAndSettle();

    verifyInOrder([
      () => repository.findByProfileLink('ali', '3f9a2b7c1d'),
      () => repository.findByProfileLink('mona', '00000000aa'),
    ]);
  });

  group('SplashScreen', () {
    Future<void> open(
      WidgetTester tester, {
      required bool loggedIn,
      String? linkTarget,
      Future<void> Function()? loadChats,
    }) async {
      final auth = _Auth();
      whenListen(
        auth,
        const Stream<AuthState>.empty(),
        initialState: const AuthInitial(),
      );
      when(auth.verifyAuthStatus).thenAnswer((_) async => loggedIn);
      final chat = _Chat();
      whenListen(
        chat,
        const Stream<ChatState>.empty(),
        initialState: ChatInitial(),
      );
      when(
        chat.hydrateRooms,
      ).thenAnswer((_) => loadChats?.call() ?? Future.value());
      final router = GoRouter(
        initialLocation: withLinkTarget(AppRouterName.splash, linkTarget),
        routes: [
          GoRoute(
            path: AppRouterName.splash,
            builder: (_, state) => MultiBlocProvider(
              providers: [
                BlocProvider<AuthCubit>.value(value: auth),
                BlocProvider<ChatCubit>.value(value: chat),
              ],
              child: SplashScreen(linkTarget: linkTargetOf(state.uri)),
            ),
          ),
          for (final path in [
            AppRouterName.home,
            AppRouterName.auth,
            AppRouterName.profileLink,
          ])
            GoRoute(
              path: path,
              builder: (_, state) => Text(
                'at ${state.uri.path} for ${linkTargetOf(state.uri)}',
                textDirection: TextDirection.ltr,
              ),
            ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      verify(auth.verifyAuthStatus).called(1);
    }

    testWidgets('goes home without a link', (tester) async {
      await open(tester, loggedIn: true);
      expect(find.text('at /home for null'), findsOneWidget);
    });

    // P18.
    testWidgets('goes home after 5 seconds when no chats come', (tester) async {
      await open(
        tester,
        loggedIn: true,
        loadChats: () => Completer<void>().future,
      );
      expect(find.text('at /home for null'), findsNothing);

      await tester.pump(const Duration(seconds: 5));
      await tester.pumpAndSettle();
      expect(find.text('at /home for null'), findsOneWidget);
    });

    testWidgets('goes to the link that opened the app', (tester) async {
      await open(tester, loggedIn: true, linkTarget: _profile);
      expect(find.text('at $_profile for null'), findsOneWidget);
    });

    testWidgets('logged out, hands the link to the login', (tester) async {
      await open(tester, loggedIn: false, linkTarget: _profile);
      expect(find.text('at /auth for $_profile'), findsOneWidget);
    });
  });
}
