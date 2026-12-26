import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:ciro_chat_app/core/di/injection.dart';
import 'package:ciro_chat_app/core/routing/app_router.dart'
    show reelsRouteObserver;
import 'package:ciro_chat_app/features/auth/data/datasources/auth_local_data_source.dart';
import 'package:ciro_chat_app/features/profile/presentation/bloc/profile_cubit.dart';
import 'package:ciro_chat_app/features/reels/presentation/bloc/reels_feed_bloc.dart';
import 'package:ciro_chat_app/features/reels/presentation/pages/reels_feed_screen.dart';

import '../auth/mocks.dart';

class _MockBloc extends MockBloc<ReelsFeedEvent, ReelsFeedState>
    implements ReelsFeedBloc {}

class _MockProfile extends MockCubit<ProfileState> implements ProfileCubit {}

void main() {
  late List<ReelsFeedEvent> events;
  final navigator = GlobalKey<NavigatorState>();

  setUpAll(() => registerFallbackValue(const ReelsFeedPaused()));

  setUp(() {
    events = [];
    final bloc = _MockBloc();
    // Loading: this test is about play and pause, and needs no reel.
    when(
      () => bloc.state,
    ).thenReturn(const ReelsFeedState(status: ReelsFeedStatus.loading));
    when(() => bloc.add(any())).thenAnswer((invocation) {
      events.add(invocation.positionalArguments.single as ReelsFeedEvent);
    });
    final authLocal = MockAuthLocalDataSource();
    when(() => authLocal.getUserId()).thenAnswer((_) async => 'me');
    getIt
      ..registerSingleton<ReelsFeedBloc>(bloc)
      ..registerSingleton<AuthLocalDataSource>(authLocal);
  });

  tearDown(getIt.reset);

  Future<void> settle(WidgetTester tester) async {
    // Not `pumpAndSettle`: the skeleton never stops moving.
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
  }

  Future<void> open(WidgetTester tester, Widget page) async {
    navigator.currentState!.push(MaterialPageRoute<void>(builder: (_) => page));
    await settle(tester);
  }

  Future<void> back(WidgetTester tester) async {
    navigator.currentState!.pop();
    await settle(tester);
  }

  /// What a system popup does, such as the one for the camera permission.
  void systemPopup(WidgetTester tester) => tester.binding
    ..handleAppLifecycleStateChanged(AppLifecycleState.inactive)
    ..handleAppLifecycleStateChanged(AppLifecycleState.resumed);

  Future<void> showFeed(WidgetTester tester) {
    final profile = _MockProfile();
    when(() => profile.state).thenReturn(const ProfileState());
    return tester.pumpWidget(
      BlocProvider<ProfileCubit>.value(
        value: profile,
        child: MaterialApp(
          navigatorKey: navigator,
          navigatorObservers: [reelsRouteObserver],
          home: const ReelsFeedScreen(),
        ),
      ),
    );
  }

  testWidgets('profile, a reel, back, and the camera: all stays silent', (
    tester,
  ) async {
    await showFeed(tester);
    await open(tester, const Text('profile'));
    await open(tester, const ReelsFeedScreen(creatorId: 'me'));
    await back(tester);
    expect(events.last, const ReelsFeedPaused());

    events.clear();
    await open(tester, const Text('camera'));
    systemPopup(tester);
    await settle(tester);
    expect(events, isEmpty);
  });

  testWidgets('the feed on the screen plays again after a popup', (
    tester,
  ) async {
    await showFeed(tester);
    events.clear();
    systemPopup(tester);
    expect(events, const [ReelsFeedPaused(), ReelsFeedResumed()]);
  });

  testWidgets('a feed that closes does not stop the one below it', (
    tester,
  ) async {
    await showFeed(tester);
    await open(tester, const ReelsFeedScreen(hashtag: 'cars'));
    events.clear();
    await back(tester);
    expect(events, const [ReelsFeedResumed()]);
  });
}
