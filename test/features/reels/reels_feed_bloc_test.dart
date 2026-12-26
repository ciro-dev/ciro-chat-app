import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';
import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/features/reels/data/datasources/reels_prefetch_service.dart';
import 'package:ciro_chat_app/features/reels/domain/entities/reel.dart';
import 'package:ciro_chat_app/features/reels/domain/entities/reel_creator.dart';
import 'package:ciro_chat_app/features/reels/domain/entities/reels_page.dart';
import 'package:ciro_chat_app/features/reels/domain/repositories/reels_repository.dart';
import 'package:ciro_chat_app/features/reels/presentation/bloc/reels_feed_bloc.dart';
import 'package:ciro_chat_app/features/reels/presentation/bloc/reels_interaction_cubit.dart';
import 'package:ciro_chat_app/features/reels/presentation/services/reels_player_pool.dart';

class MockReelsRepository extends Mock implements ReelsRepository {}

class MockReelsPlayerPool extends Mock implements ReelsPlayerPool {}

class MockReelsPrefetchService extends Mock implements ReelsPrefetchService {}

Reel _reel(String id, {String creatorId = 'creator-1'}) => Reel(
  id: id,
  videoUrl: 'https://example.com/$id.mp4',
  thumbnailUrl: 'https://example.com/$id.jpg',
  createdAt: DateTime(2026, 1, 1),
  creator: ReelCreator(
    id: creatorId,
    name: 'Creator',
    avatarUrl: '',
    viewerFollowing: false,
  ),
  likesCount: 0,
  commentsCount: 0,
  sharesCount: 0,
  viewerLiked: false,
);

/// A list long enough that `ReelsPageChanged` never auto-triggers the
/// next-page fetch on its own (keeps FR-007 auto-pagination isolated to the
/// tests that specifically exercise it).
List<Reel> _longList(int count) => List.generate(count, (i) => _reel('r$i'));

void main() {
  late MockReelsRepository repository;
  late MockReelsPlayerPool playerPool;
  late MockReelsPrefetchService prefetchService;
  late ReelsInteractionCubit interactionCubit;

  setUp(() {
    repository = MockReelsRepository();
    playerPool = MockReelsPlayerPool();
    prefetchService = MockReelsPrefetchService();
    interactionCubit = ReelsInteractionCubit(repository);
    when(() => playerPool.syncWindow(any(), any())).thenReturn(null);
    when(() => playerPool.pauseAll()).thenReturn(null);
    when(() => playerPool.disposeAll()).thenReturn(null);
    when(() => playerPool.evict(any())).thenReturn(null);
    when(() => prefetchService.prefetch(any())).thenAnswer((_) async {});
    // Broad fallback so any cursor not explicitly stubbed by a test just
    // returns an exhausted page instead of throwing MissingStubError.
    when(
      () => repository.fetchFeed(
        cursor: any(named: 'cursor'),
        creatorId: any(named: 'creatorId'),
      ),
    ).thenAnswer(
      (_) async => const Right(ReelsPage(items: [], nextCursor: null)),
    );
    // FR-048: fired on every page-changed/started event — stubbed broadly so
    // tests unrelated to view recording don't need to know about it.
    when(
      () => repository.recordView(any()),
    ).thenAnswer((_) async => const Right(0));
  });

  ReelsFeedBloc build() =>
      ReelsFeedBloc(repository, playerPool, prefetchService, interactionCubit);

  blocTest<ReelsFeedBloc, ReelsFeedState>(
    'ReelsFeedStarted loads the first page and syncs the player window at index 0',
    setUp: () {
      when(
        () => repository.fetchFeed(cursor: null, creatorId: null),
      ).thenAnswer(
        (_) async => Right(ReelsPage(items: _longList(5), nextCursor: '5')),
      );
    },
    build: build,
    act: (bloc) => bloc.add(const ReelsFeedStarted()),
    expect: () => [
      isA<ReelsFeedState>().having(
        (s) => s.status,
        'status',
        ReelsFeedStatus.loading,
      ),
      isA<ReelsFeedState>()
          .having((s) => s.status, 'status', ReelsFeedStatus.ready)
          .having((s) => s.reels.length, 'reels.length', 5)
          .having((s) => s.currentIndex, 'currentIndex', 0),
    ],
    verify: (_) {
      verify(() => playerPool.syncWindow(0, any())).called(1);
      verify(() => prefetchService.prefetch(any())).called(1);
    },
  );

  blocTest<ReelsFeedBloc, ReelsFeedState>(
    'ReelsFeedStarted emits an error state with the failure message on repository failure',
    setUp: () {
      when(
        () => repository.fetchFeed(cursor: null, creatorId: null),
      ).thenAnswer((_) async => Left(ServerFailure('offline')));
    },
    build: build,
    act: (bloc) => bloc.add(const ReelsFeedStarted()),
    expect: () => [
      isA<ReelsFeedState>().having(
        (s) => s.status,
        'status',
        ReelsFeedStatus.loading,
      ),
      isA<ReelsFeedState>()
          .having((s) => s.status, 'status', ReelsFeedStatus.error)
          .having((s) => s.errorMessage, 'errorMessage', 'offline'),
    ],
  );

  blocTest<ReelsFeedBloc, ReelsFeedState>(
    'ReelsPageChanged updates currentIndex and re-syncs the player window',
    setUp: () {
      when(
        () => repository.fetchFeed(cursor: null, creatorId: null),
      ).thenAnswer(
        (_) async => Right(ReelsPage(items: _longList(10), nextCursor: '10')),
      );
    },
    build: build,
    act: (bloc) async {
      bloc.add(const ReelsFeedStarted());
      await Future<void>.delayed(Duration.zero);
      bloc.add(const ReelsPageChanged(1));
    },
    skip: 2,
    expect: () => [
      isA<ReelsFeedState>().having((s) => s.currentIndex, 'currentIndex', 1),
    ],
    verify: (_) {
      verify(() => playerPool.syncWindow(1, any())).called(1);
    },
  );

  blocTest<ReelsFeedBloc, ReelsFeedState>(
    'ReelsFeedPaused pauses the pool without changing currentIndex; '
    'ReelsFeedResumed re-syncs at the preserved index',
    setUp: () {
      when(
        () => repository.fetchFeed(cursor: null, creatorId: null),
      ).thenAnswer(
        (_) async => Right(ReelsPage(items: _longList(10), nextCursor: '10')),
      );
    },
    build: build,
    act: (bloc) async {
      bloc.add(const ReelsFeedStarted());
      await Future<void>.delayed(Duration.zero);
      bloc.add(const ReelsPageChanged(1));
      bloc.add(const ReelsFeedPaused());
      bloc.add(const ReelsFeedResumed());
    },
    verify: (bloc) {
      expect(bloc.state.currentIndex, 1);
      verify(() => playerPool.pauseAll()).called(1);
      // Once for the initial load (index 0), once for the explicit page
      // change (index 1), once more on resume (index 1 again).
      verify(() => playerPool.syncWindow(0, any())).called(1);
      verify(() => playerPool.syncWindow(1, any())).called(2);
    },
  );

  group('US2 — infinite pagination', () {
    blocTest<ReelsFeedBloc, ReelsFeedState>(
      'ReelsPageChanged near the end auto-triggers ReelsNextPageRequested and appends the page (FR-007)',
      setUp: () {
        when(
          () => repository.fetchFeed(cursor: null, creatorId: null),
        ).thenAnswer(
          (_) async => Right(ReelsPage(items: _longList(5), nextCursor: '5')),
        );
        when(
          () => repository.fetchFeed(cursor: '5', creatorId: null),
        ).thenAnswer(
          (_) async => Right(ReelsPage(items: _longList(5), nextCursor: '10')),
        );
      },
      build: build,
      act: (bloc) async {
        bloc.add(const ReelsFeedStarted());
        await Future<void>.delayed(Duration.zero);
        // Index 3 of 5 items → only 1 unseen ahead, below the threshold (3).
        bloc.add(const ReelsPageChanged(3));
        await Future<void>.delayed(Duration.zero);
      },
      verify: (bloc) {
        expect(bloc.state.reels.length, 10);
        expect(bloc.state.nextCursor, '10');
        verify(
          () => repository.fetchFeed(cursor: '5', creatorId: null),
        ).called(1);
      },
    );

    blocTest<ReelsFeedBloc, ReelsFeedState>(
      'the main feed loop never dead-ends: nextCursor is never null across repeated pagination (FR-007)',
      setUp: () {
        when(
          () => repository.fetchFeed(cursor: null, creatorId: null),
        ).thenAnswer(
          (_) async => Right(ReelsPage(items: _longList(2), nextCursor: '2')),
        );
        when(
          () => repository.fetchFeed(cursor: '2', creatorId: null),
        ).thenAnswer(
          (_) async => Right(ReelsPage(items: _longList(2), nextCursor: '4')),
        );
      },
      build: build,
      act: (bloc) async {
        bloc.add(const ReelsFeedStarted());
        await Future<void>.delayed(Duration.zero);
        bloc.add(const ReelsNextPageRequested());
        await Future<void>.delayed(Duration.zero);
      },
      verify: (bloc) {
        expect(bloc.state.nextCursor, isNotNull);
      },
    );

    blocTest<ReelsFeedBloc, ReelsFeedState>(
      'a second ReelsNextPageRequested while one is in flight is dropped, not queued',
      setUp: () {
        when(
          () => repository.fetchFeed(cursor: null, creatorId: null),
        ).thenAnswer(
          (_) async => Right(ReelsPage(items: _longList(5), nextCursor: '5')),
        );
      },
      build: build,
      act: (bloc) async {
        bloc.add(const ReelsFeedStarted());
        await Future<void>.delayed(Duration.zero);
        // Both fire before the first fetchFeed('5') resolves.
        bloc.add(const ReelsNextPageRequested());
        bloc.add(const ReelsNextPageRequested());
        await Future<void>.delayed(Duration.zero);
      },
      verify: (_) {
        verify(
          () => repository.fetchFeed(cursor: '5', creatorId: null),
        ).called(1);
      },
    );
  });

  group('US2 — per-item failure (FR-035)', () {
    blocTest<ReelsFeedBloc, ReelsFeedState>(
      'ReelsItemOpenFailed marks that reel id as failed without touching others',
      setUp: () {
        when(
          () => repository.fetchFeed(cursor: null, creatorId: null),
        ).thenAnswer(
          (_) async => Right(ReelsPage(items: _longList(5), nextCursor: '5')),
        );
      },
      build: build,
      act: (bloc) async {
        bloc.add(const ReelsFeedStarted());
        await Future<void>.delayed(Duration.zero);
        bloc.add(const ReelsItemOpenFailed(2));
      },
      skip: 2,
      expect: () => [
        isA<ReelsFeedState>().having((s) => s.failedItemIds, 'failedItemIds', {
          'r2',
        }),
      ],
    );

    blocTest<ReelsFeedBloc, ReelsFeedState>(
      'ReelsItemRetryRequested clears the failure and evicts+resyncs that index',
      setUp: () {
        when(
          () => repository.fetchFeed(cursor: null, creatorId: null),
        ).thenAnswer(
          (_) async => Right(ReelsPage(items: _longList(5), nextCursor: '5')),
        );
      },
      build: build,
      act: (bloc) async {
        bloc.add(const ReelsFeedStarted());
        await Future<void>.delayed(Duration.zero);
        bloc.add(const ReelsItemOpenFailed(2));
        bloc.add(const ReelsItemRetryRequested(2));
      },
      verify: (bloc) {
        expect(bloc.state.failedItemIds, isEmpty);
        verify(() => playerPool.evict(2)).called(1);
      },
    );
  });

  group('US6 — deep-link seeding', () {
    blocTest<ReelsFeedBloc, ReelsFeedState>(
      'ReelsFeedStarted(initialReelId) fetches that reel first, leads the feed with it, and dedupes it out of the regular page',
      setUp: () {
        when(
          () => repository.fetchReel('r0'),
        ).thenAnswer((_) async => Right(_reel('r0')));
        when(
          () => repository.fetchFeed(cursor: null, creatorId: null),
        ).thenAnswer(
          (_) async => Right(ReelsPage(items: _longList(3), nextCursor: '3')),
        );
      },
      build: build,
      act: (bloc) => bloc.add(const ReelsFeedStarted(initialReelId: 'r0')),
      expect: () => [
        isA<ReelsFeedState>()
            .having((s) => s.status, 'status', ReelsFeedStatus.loadingDeepLink)
            .having((s) => s.initialReelId, 'initialReelId', 'r0'),
        isA<ReelsFeedState>().having(
          (s) => s.status,
          'status',
          ReelsFeedStatus.loading,
        ),
        isA<ReelsFeedState>()
            .having((s) => s.status, 'status', ReelsFeedStatus.ready)
            .having((s) => s.reels.map((r) => r.id).toList(), 'reel order', [
              'r0',
              'r1',
              'r2',
            ])
            .having((s) => s.deepLinkFailed, 'deepLinkFailed', false),
      ],
      verify: (_) {
        verify(() => playerPool.syncWindow(0, any())).called(1);
      },
    );

    blocTest<ReelsFeedBloc, ReelsFeedState>(
      'an unknown/deleted linked reel sets deepLinkFailed and falls back to the regular feed (FR-043)',
      setUp: () {
        when(
          () => repository.fetchReel('missing'),
        ).thenAnswer((_) async => Left(ServerFailure('Reel not found')));
        when(
          () => repository.fetchFeed(cursor: null, creatorId: null),
        ).thenAnswer(
          (_) async => Right(ReelsPage(items: _longList(3), nextCursor: '3')),
        );
      },
      build: build,
      act: (bloc) => bloc.add(const ReelsFeedStarted(initialReelId: 'missing')),
      verify: (bloc) {
        expect(bloc.state.status, ReelsFeedStatus.ready);
        expect(bloc.state.deepLinkFailed, true);
        expect(bloc.state.reels.map((r) => r.id).toList(), ['r0', 'r1', 'r2']);
      },
    );

    blocTest<ReelsFeedBloc, ReelsFeedState>(
      'returning to the main tab after a creator-scoped/deep-linked view clears the stale scope and reloads (scope-mismatch guard)',
      setUp: () {
        when(
          () => repository.fetchFeed(cursor: null, creatorId: 'creator-x'),
        ).thenAnswer(
          (_) async =>
              Right(ReelsPage(items: [_reel('cx-1')], nextCursor: null)),
        );
        when(
          () => repository.fetchFeed(cursor: null, creatorId: null),
        ).thenAnswer(
          (_) async => Right(ReelsPage(items: _longList(3), nextCursor: '3')),
        );
      },
      build: build,
      act: (bloc) async {
        bloc.add(const ReelsFeedStarted(creatorId: 'creator-x'));
        await Future<void>.delayed(Duration.zero);
        expect(bloc.state.creatorId, 'creator-x');
        // Simulates the main tab screen re-mounting after a scope change —
        // ReelsFeedScreen would dispatch a fresh Started, not Resumed, here.
        bloc.add(const ReelsFeedStarted());
        await Future<void>.delayed(Duration.zero);
      },
      verify: (bloc) {
        expect(bloc.state.creatorId, isNull);
        expect(bloc.state.reels.map((r) => r.id).toList(), ['r0', 'r1', 'r2']);
      },
    );

    // v6: public Reposts scoped feed.
    blocTest<ReelsFeedBloc, ReelsFeedState>(
      "listSource 'reposted' fetches via fetchReposted with the target userId",
      setUp: () {
        when(
          () => repository.fetchReposted(userId: 'u-9', cursor: null),
        ).thenAnswer(
          (_) async =>
              Right(ReelsPage(items: [_reel('rp-1')], nextCursor: null)),
        );
      },
      build: build,
      act: (bloc) => bloc.add(
        const ReelsFeedStarted(listSource: 'reposted', listSourceUserId: 'u-9'),
      ),
      verify: (bloc) {
        verify(
          () => repository.fetchReposted(userId: 'u-9', cursor: null),
        ).called(1);
        expect(bloc.state.listSource, 'reposted');
        expect(bloc.state.listSourceUserId, 'u-9');
        expect(bloc.state.reels.single.id, 'rp-1');
      },
    );
  });

  group('US12 — Following/For You tabs (FR-074/FR-075, v4)', () {
    blocTest<ReelsFeedBloc, ReelsFeedState>(
      'ReelsFeedScopeChanged(following) fetches via fetchFollowing, not fetchFeed',
      setUp: () {
        when(
          () => repository.fetchFeed(cursor: null, creatorId: null),
        ).thenAnswer(
          (_) async => Right(ReelsPage(items: _longList(3), nextCursor: null)),
        );
        when(() => repository.fetchFollowing(cursor: null)).thenAnswer(
          (_) async => Right(
            ReelsPage(items: [_reel('f0'), _reel('f1')], nextCursor: null),
          ),
        );
      },
      build: build,
      act: (bloc) async {
        bloc.add(const ReelsFeedStarted());
        await Future<void>.delayed(Duration.zero);
        bloc.add(const ReelsFeedScopeChanged(ReelFeedScope.following));
        await Future<void>.delayed(Duration.zero);
      },
      verify: (bloc) {
        verify(() => repository.fetchFollowing(cursor: null)).called(1);
        expect(bloc.state.feedScope, ReelFeedScope.following);
        expect(bloc.state.reels.map((r) => r.id).toList(), ['f0', 'f1']);
      },
    );

    blocTest<ReelsFeedBloc, ReelsFeedState>(
      'switching back to a previously-visited scope restores its snapshot instantly — no second fetch',
      setUp: () {
        when(
          () => repository.fetchFeed(cursor: null, creatorId: null),
        ).thenAnswer(
          (_) async => Right(ReelsPage(items: _longList(3), nextCursor: null)),
        );
        when(() => repository.fetchFollowing(cursor: null)).thenAnswer(
          (_) async => Right(ReelsPage(items: [_reel('f0')], nextCursor: null)),
        );
      },
      build: build,
      act: (bloc) async {
        bloc.add(const ReelsFeedStarted()); // For You, page 1
        await Future<void>.delayed(Duration.zero);
        bloc.add(
          ReelsPageChanged(1),
        ); // move within For You before switching away
        bloc.add(
          const ReelsFeedScopeChanged(ReelFeedScope.following),
        ); // fetches Following
        await Future<void>.delayed(Duration.zero);
        bloc.add(
          const ReelsFeedScopeChanged(ReelFeedScope.forYou),
        ); // should restore, not refetch
        await Future<void>.delayed(Duration.zero);
      },
      verify: (bloc) {
        // Exactly one fetchFeed call for the whole sequence — the return to
        // For You must NOT trigger a second one.
        verify(
          () => repository.fetchFeed(cursor: null, creatorId: null),
        ).called(1);
        verify(() => repository.fetchFollowing(cursor: null)).called(1);
        expect(bloc.state.feedScope, ReelFeedScope.forYou);
        expect(bloc.state.currentIndex, 1);
        expect(bloc.state.reels.map((r) => r.id).toList(), ['r0', 'r1', 'r2']);
      },
    );

    blocTest<ReelsFeedBloc, ReelsFeedState>(
      'is a no-op for a scoped view (e.g. a creator-scoped feed)',
      setUp: () {
        when(
          () => repository.fetchFeed(cursor: null, creatorId: 'creator-x'),
        ).thenAnswer(
          (_) async => Right(ReelsPage(items: _longList(2), nextCursor: null)),
        );
      },
      build: build,
      act: (bloc) async {
        bloc.add(const ReelsFeedStarted(creatorId: 'creator-x'));
        await Future<void>.delayed(Duration.zero);
        bloc.add(const ReelsFeedScopeChanged(ReelFeedScope.following));
        await Future<void>.delayed(Duration.zero);
      },
      verify: (bloc) {
        verifyNever(
          () => repository.fetchFollowing(cursor: any(named: 'cursor')),
        );
        expect(bloc.state.feedScope, ReelFeedScope.forYou);
      },
    );
  });

  group('ReelsCreatorBlocked', () {
    // Reels a1, a2 ... are by "a", b1 ... by "b", the one to block.
    ReelsFeedState feed(
      List<String> ids, {
      int at = 0,
      Map<ReelFeedScope, ReelsScopeSnapshot> otherTab = const {},
    }) => ReelsFeedState(
      status: ReelsFeedStatus.ready,
      reels: [for (final id in ids) _reel(id, creatorId: id[0])],
      currentIndex: at,
      scopeSnapshots: otherTab,
    );

    Future<ReelsFeedBloc> blockB(
      ReelsFeedState state, {
      bool paused = false,
    }) async {
      final bloc = build()..emit(state);
      addTearDown(bloc.close);
      if (paused) bloc.add(const ReelsFeedPaused());
      bloc.add(const ReelsCreatorBlocked('b'));
      await Future<void>.delayed(Duration.zero);
      return bloc;
    }

    Iterable<String> ids(List<Reel> reels) => reels.map((r) => r.id);

    test('takes out their reels and stays on the same reel', () async {
      final bloc = await blockB(feed(['a1', 'b1', 'a2', 'b2'], at: 2));

      expect(ids(bloc.state.reels), ['a1', 'a2']);
      expect(bloc.state.currentIndex, 1);
      // Players belong to an index, so they start again.
      verifyInOrder([
        () => playerPool.disposeAll(),
        () => playerPool.syncWindow(1, bloc.state.reels),
      ]);
    });

    test('moves on when their reel was on the screen', () async {
      final next = await blockB(feed(['a1', 'b1', 'a2'], at: 1));
      expect(next.state.currentIndex, 1);
      expect(ids(next.state.reels), ['a1', 'a2']);

      final last = await blockB(feed(['a1', 'b1'], at: 1));
      expect(last.state.currentIndex, 0);

      final nothingLeft = await blockB(feed(['b1', 'b2'], at: 1));
      expect(nothingLeft.state.reels, isEmpty);
      expect(nothingLeft.state.currentIndex, 0);
    });

    test('also takes them out of the other tab', () async {
      final bloc = await blockB(
        feed(
          ['a1'],
          otherTab: {
            ReelFeedScope.following: ReelsScopeSnapshot(
              reels: [
                _reel('b1', creatorId: 'b'),
                _reel('a2', creatorId: 'a'),
              ],
              currentIndex: 1,
              nextCursor: '9',
            ),
          },
        ),
      );

      final other = bloc.state.scopeSnapshots[ReelFeedScope.following]!;
      expect(ids(other.reels), ['a2']);
      expect(other.currentIndex, 0);
      expect(other.nextCursor, '9');
      // Nothing changed in the open tab, so its video plays on.
      verifyNever(() => playerPool.disposeAll());
    });

    test('starts no video while another page covers the feed', () async {
      await blockB(feed(['a1', 'b1']), paused: true);
      verify(() => playerPool.disposeAll()).called(1);
      verifyNever(() => playerPool.syncWindow(any(), any()));
    });
  });

  group('Polish — logout teardown (constitution V-A)', () {
    blocTest<ReelsFeedBloc, ReelsFeedState>(
      'resetForLogout() disposes the player pool and returns to a pristine initial state',
      setUp: () {
        when(
          () => repository.fetchFeed(cursor: null, creatorId: null),
        ).thenAnswer(
          (_) async => Right(ReelsPage(items: _longList(5), nextCursor: '5')),
        );
      },
      build: build,
      act: (bloc) async {
        bloc.add(const ReelsFeedStarted());
        await Future<void>.delayed(Duration.zero);
        bloc.add(const ReelsPageChanged(2));
        bloc.resetForLogout();
      },
      verify: (bloc) {
        expect(bloc.state, const ReelsFeedState());
        verify(() => playerPool.disposeAll()).called(greaterThanOrEqualTo(1));
      },
    );
  });

  group('an answer that comes after another list took the screen', () {
    late Completer<Either<Failure, ReelsPage>> late1;

    Right<Failure, ReelsPage> page(String prefix, String? cursor) => Right(
      ReelsPage(
        items: List.generate(5, (i) => _reel('$prefix$i')),
        nextCursor: cursor,
      ),
    );
    List<String> ids(ReelsFeedBloc bloc) =>
        bloc.state.reels.map((r) => r.id).toList();
    const wait = Duration(milliseconds: 1);

    setUp(() {
      late1 = Completer();
      when(
        () => repository.fetchFollowing(cursor: null),
      ).thenAnswer((_) async => page('following', 'f5'));
    });

    test('a first page does not land in the other tab', () async {
      when(
        () => repository.fetchFeed(cursor: null, creatorId: null),
      ).thenAnswer((_) => late1.future);
      final bloc = build()..add(const ReelsFeedStarted());
      await Future<void>.delayed(wait);
      bloc.add(const ReelsFeedScopeChanged(ReelFeedScope.following));
      await Future<void>.delayed(wait);
      late1.complete(page('forYou', '5'));
      await Future<void>.delayed(wait);

      expect(ids(bloc).first, 'following0');
      expect(bloc.state.nextCursor, 'f5');
      // For You did not finish, so it loads again and is not empty.
      when(
        () => repository.fetchFeed(cursor: null, creatorId: null),
      ).thenAnswer((_) async => page('again', '5'));
      bloc.add(const ReelsFeedScopeChanged(ReelFeedScope.forYou));
      await Future<void>.delayed(wait);
      expect(ids(bloc).first, 'again0');
      await bloc.close();
    });

    test('a next page does not land in the other tab', () async {
      when(
        () => repository.fetchFeed(cursor: null, creatorId: null),
      ).thenAnswer((_) async => page('forYou', '5'));
      when(
        () => repository.fetchFeed(cursor: '5', creatorId: null),
      ).thenAnswer((_) => late1.future);
      when(
        () => repository.fetchFollowing(cursor: 'f5'),
      ).thenAnswer((_) async => page('more', null));
      final bloc = build()..add(const ReelsFeedStarted());
      await Future<void>.delayed(wait);
      bloc.add(const ReelsNextPageRequested());
      await Future<void>.delayed(wait);
      bloc.add(const ReelsFeedScopeChanged(ReelFeedScope.following));
      await Future<void>.delayed(wait);
      late1.complete(page('late', '10'));
      await Future<void>.delayed(wait);

      expect(ids(bloc), hasLength(5));
      expect(bloc.state.nextCursor, 'f5');
      // The new tab can still ask for its own next page.
      bloc.add(const ReelsNextPageRequested());
      await Future<void>.delayed(wait);
      expect(ids(bloc).last, 'more4');
      await bloc.close();
    });

    test('a quick change back and forth ends on the last tab', () async {
      when(
        () => repository.fetchFeed(cursor: null, creatorId: null),
      ).thenAnswer((_) async => page('forYou', '5'));
      when(
        () => repository.fetchFollowing(cursor: null),
      ).thenAnswer((_) => late1.future);
      final bloc = build()..add(const ReelsFeedStarted());
      await Future<void>.delayed(wait);
      bloc
        ..add(const ReelsFeedScopeChanged(ReelFeedScope.following))
        ..add(const ReelsFeedScopeChanged(ReelFeedScope.forYou));
      await Future<void>.delayed(wait);
      late1.complete(page('following', 'f5'));
      await Future<void>.delayed(wait);

      expect(bloc.state.feedScope, ReelFeedScope.forYou);
      expect(ids(bloc).first, 'forYou0');
      await bloc.close();
    });
  });

  group('while the feed is off the screen', () {
    setUp(() {
      when(
        () => playerPool.syncWindow(any(), any(), play: any(named: 'play')),
      ).thenReturn(null);
    });

    void neverPlayed() {
      verifyNever(() => playerPool.syncWindow(any(), any(), play: true));
      verify(() => playerPool.syncWindow(0, any(), play: false)).called(1);
    }

    test('a reel that finishes loading does not play', () async {
      final answer = Completer<Either<Failure, ReelsPage>>();
      when(
        () => repository.fetchFeed(cursor: null, creatorId: null),
      ).thenAnswer((_) => answer.future);
      final bloc = build()..add(const ReelsFeedStarted());
      await Future<void>.delayed(Duration.zero);
      bloc.add(const ReelsFeedPaused());
      await Future<void>.delayed(Duration.zero);
      answer.complete(Right(ReelsPage(items: _longList(5), nextCursor: '5')));
      await Future<void>.delayed(Duration.zero);

      neverPlayed();
      bloc.add(const ReelsFeedResumed());
      await Future<void>.delayed(Duration.zero);
      verify(() => playerPool.syncWindow(0, any(), play: true)).called(1);
      await bloc.close();
    });

    test('a refresh, as after an upload, does not play', () async {
      when(
        () => repository.fetchFeed(cursor: null, creatorId: null),
      ).thenAnswer(
        (_) async => Right(ReelsPage(items: _longList(5), nextCursor: '5')),
      );
      final bloc = build()
        ..add(const ReelsFeedPaused())
        ..add(const ReelsRefreshRequested());
      await Future<void>.delayed(const Duration(milliseconds: 1));

      expect(bloc.state.status, ReelsFeedStatus.ready);
      neverPlayed();
      await bloc.close();
    });
  });
}
