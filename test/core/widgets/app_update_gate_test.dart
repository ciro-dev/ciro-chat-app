import 'package:bloc_test/bloc_test.dart';
import 'package:ciro_chat_app/core/di/injection.dart';
import 'package:ciro_chat_app/core/network/dio_client.dart';
import 'package:ciro_chat_app/core/widgets/app_update_gate.dart';
import 'package:ciro_chat_app/features/video_call/presentation/bloc/call_cubit.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:plugin_platform_interface/plugin_platform_interface.dart';
import 'package:url_launcher_platform_interface/link.dart';
import 'package:url_launcher_platform_interface/url_launcher_platform_interface.dart';

import '../../features/family_allowance/presentation/ui_test_helpers.dart';

class _CallCubit extends MockCubit<CallState> implements CallCubit {}

class _DioClient extends Mock implements DioClient {}

class _Dio extends Mock implements Dio {}

class _Launcher extends UrlLauncherPlatform with MockPlatformInterfaceMixin {
  final opened = <String>[];

  @override
  LinkDelegate? get linkDelegate => null;

  @override
  Future<bool> launchUrl(String url, LaunchOptions options) async {
    opened.add(url);
    return true;
  }
}

const _store = 'https://play.google.com/store/apps/details?id=x';
const _ringing = CallIncoming(
  callerId: 'u2',
  callerName: 'Alice',
  isVideo: false,
);

void main() {
  late _Dio dio;
  late _CallCubit calls;

  setUpAll(() async {
    await initUiTests();
    PackageInfo.setMockInitialValues(
      appName: 'Ciro',
      packageName: 'com.cirochat.app',
      version: '1.2.3',
      buildNumber: '45',
      buildSignature: '',
    );
  });

  setUp(() {
    dio = _Dio();
    calls = _CallCubit();
    whenListen(
      calls,
      const Stream<CallState>.empty(),
      initialState: const CallIdle(),
    );
    final client = _DioClient();
    when(() => client.dio).thenReturn(dio);
    getIt.registerSingleton<DioClient>(client);
    addTearDown(() => getIt.unregister<DioClient>());
  });

  Future<Response<dynamic>> request() => dio.get<dynamic>(
    '/app/version',
    queryParameters: any(named: 'queryParameters'),
    options: any(named: 'options'),
  );

  /// The server's answer; null when it can't be reached.
  void answer(Object? data) => when(request).thenAnswer((_) async {
    final options = RequestOptions();
    if (data == null) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'offline',
      );
    }
    return Response(requestOptions: options, data: {'data': data});
  });

  void minimum(int build) =>
      answer({'minimumBuild': build, 'storeUrl': build == 0 ? null : _store});

  Future<void> open(
    WidgetTester tester, {
    Locale locale = const Locale('en'),
  }) => pumpUi(
    tester,
    const AppUpdateGate(child: Text('the app')),
    providers: [BlocProvider<CallCubit>.value(value: calls)],
    locale: locale,
    textScale: 2,
    height: 700,
    scaffold: true,
  );

  Finder page([Locale locale = const Locale('en')]) =>
      find.text(tr(locale, 'app_update.title'));

  Future<void> comeBack(WidgetTester tester) async {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await tester.pumpAndSettle();
  }

  for (final locale in kLocales) {
    testWidgets('an old app shows only the way to the store ($locale)', (
      tester,
    ) async {
      final launcher = _Launcher();
      final before = UrlLauncherPlatform.instance;
      UrlLauncherPlatform.instance = launcher;
      addTearDown(() => UrlLauncherPlatform.instance = before);
      minimum(46);

      await open(tester, locale: locale);

      expect(page(locale), findsOneWidget);
      expect(find.text('the app').hitTestable(), findsNothing);
      expectHealthyScreen(tester, locale);
      await tester.tap(find.text(tr(locale, 'app_update.button')));
      await tester.pump();
      expect(launcher.opened, [_store]);
      expect(page(locale), findsOneWidget);
    });
  }

  for (final (name, data) in [
    ('the build is new enough', {'minimumBuild': 45, 'storeUrl': _store}),
    ('nothing is set', {'minimumBuild': 0, 'storeUrl': null}),
    ('there is no internet', null),
    ('the answer is strange', {'hello': 'world'}),
    ('there is no store link', {'minimumBuild': 46, 'storeUrl': null}),
  ]) {
    testWidgets('the app works when $name', (tester) async {
      answer(data);
      await open(tester);
      expect(page(), findsNothing);
      expect(find.text('the app').hitTestable(), findsOneWidget);
    });
  }

  testWidgets('waits for the end of a call', (tester) async {
    minimum(46);
    whenListen(
      calls,
      Stream.fromFuture(
        Future.delayed(const Duration(seconds: 5), () => const CallEnded()),
      ),
      initialState: _ringing,
    );

    await open(tester);
    expect(page(), findsNothing);

    await tester.pump(const Duration(seconds: 5));
    await tester.pump();
    expect(page(), findsOneWidget);
  });

  testWidgets('asks again on return only without an answer, or while the page '
      'is open', (tester) async {
    answer(null);
    await open(tester);
    verify(request).called(1);

    minimum(46);
    await comeBack(tester);
    verify(request).called(1);
    expect(page(), findsOneWidget);

    minimum(0);
    await comeBack(tester);
    verify(request).called(1);
    expect(page(), findsNothing);

    await comeBack(tester);
    verifyNever(request);
  });

  testWidgets('covers dialogs, and the back button closes nothing', (
    tester,
  ) async {
    answer(null);
    final router = GoRouter(
      routes: [
        GoRoute(path: '/', builder: (_, _) => const Text('home')),
        GoRoute(path: '/chat', builder: (_, _) => const Text('chat')),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      BlocProvider<CallCubit>.value(
        value: calls,
        child: MaterialApp.router(
          routerConfig: router,
          builder: (_, app) => AppUpdateGate(child: app!),
        ),
      ),
    );
    router.push('/chat');
    await tester.pumpAndSettle();
    minimum(46);
    await comeBack(tester);
    expect(find.text('chat').hitTestable(), findsNothing);

    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    minimum(0);
    await comeBack(tester);
    expect(find.text('chat').hitTestable(), findsOneWidget);
  });
}
