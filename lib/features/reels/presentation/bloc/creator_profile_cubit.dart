import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:fpdart/fpdart.dart';
import 'package:injectable/injectable.dart';
import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/features/reels/domain/entities/creator_profile.dart';
import 'package:ciro_chat_app/features/reels/domain/entities/reel.dart';
import 'package:ciro_chat_app/features/reels/domain/entities/reels_page.dart';
import 'package:ciro_chat_app/features/reels/domain/repositories/reels_repository.dart';
import 'reels_interaction_cubit.dart';

enum CreatorProfileStatus { initial, loading, ready, error }

/// Lazy-loaded state for the owner-only Liked/Saved tabs (US8) — absent
/// (`null`) until the tab is first opened.
enum SelfTabStatus { loading, ready, error }

enum SelfTab { liked, saved, reposted }

class SelfTabState extends Equatable {
  const SelfTabState({
    required this.status,
    this.videos = const [],
    this.nextCursor,
    this.loadingMore = false,
    this.loadMoreFailed = false,
  });

  final SelfTabStatus status;
  final List<Reel> videos;

  /// Null when all videos are here.
  final String? nextCursor;
  final bool loadingMore;
  final bool loadMoreFailed;

  @override
  List<Object?> get props => [
    status,
    videos,
    nextCursor,
    loadingMore,
    loadMoreFailed,
  ];
}

class CreatorProfileState extends Equatable {
  const CreatorProfileState({
    this.status = CreatorProfileStatus.initial,
    this.profile,
    this.likedTab,
    this.savedTab,
    this.repostedTab,
  });

  final CreatorProfileStatus status;
  final CreatorProfile? profile;

  /// Owner-only (FR-050/051) — never populated for a non-self profile.
  final SelfTabState? likedTab;
  final SelfTabState? savedTab;

  /// v6: public Reposts tab — populated for ANY profile (self or not), since
  /// reposting is a public distribution mechanic.
  final SelfTabState? repostedTab;

  SelfTabState? tab(SelfTab tab) => switch (tab) {
    SelfTab.liked => likedTab,
    SelfTab.saved => savedTab,
    SelfTab.reposted => repostedTab,
  };

  CreatorProfileState withTab(SelfTab tab, SelfTabState value) => switch (tab) {
    SelfTab.liked => copyWith(likedTab: value),
    SelfTab.saved => copyWith(savedTab: value),
    SelfTab.reposted => copyWith(repostedTab: value),
  };

  CreatorProfileState copyWith({
    CreatorProfileStatus? status,
    CreatorProfile? profile,
    SelfTabState? likedTab,
    SelfTabState? savedTab,
    SelfTabState? repostedTab,
  }) {
    return CreatorProfileState(
      status: status ?? this.status,
      profile: profile ?? this.profile,
      likedTab: likedTab ?? this.likedTab,
      savedTab: savedTab ?? this.savedTab,
      repostedTab: repostedTab ?? this.repostedTab,
    );
  }

  @override
  List<Object?> get props => [status, profile, likedTab, savedTab, repostedTab];
}

/// `@injectable` (not session-scoped) — a fresh instance per profile screen
/// push, since the user may navigate to several different creators' profiles
/// in one session (FR-023).
@injectable
class CreatorProfileCubit extends Cubit<CreatorProfileState> {
  CreatorProfileCubit(this._repository, this._interactionCubit)
    : super(const CreatorProfileState());

  final ReelsRepository _repository;
  final ReelsInteractionCubit _interactionCubit;

  Future<void> load(String userId) async {
    emit(state.copyWith(status: CreatorProfileStatus.loading));
    final result = await _repository.fetchProfile(userId);
    // The screen may have been popped (cubit closed) while awaiting.
    if (isClosed) return;
    result.fold(
      (failure) => emit(state.copyWith(status: CreatorProfileStatus.error)),
      (profile) {
        emit(
          state.copyWith(status: CreatorProfileStatus.ready, profile: profile),
        );
        _interactionCubit.seedFollow(
          profile.id,
          following: profile.viewerFollowing,
          followersCount: profile.followersCount,
        );
      },
    );
  }

  /// Lazily fetches the caller's Liked Videos tab (US8, FR-051) — only ever
  /// called when `profile.isSelf` (owner-only privacy enforced by the UI;
  /// the backend is also caller-scoped regardless).
  Future<void> loadLikedTab() => _openTab(SelfTab.liked);

  /// Lazily fetches the caller's Saved Videos tab (US8, FR-050).
  Future<void> loadSavedTab() => _openTab(SelfTab.saved);

  /// v6: lazily fetches the viewed profile's public Reposts tab. Unlike
  /// liked/saved this targets the profile owner (`state.profile.id`), not the
  /// caller — reposts are public.
  Future<void> loadRepostedTab() async {
    if (state.profile != null) await _openTab(SelfTab.reposted);
  }

  Future<void> _openTab(SelfTab tab) async {
    if (state.tab(tab) != null) return;
    emit(state.withTab(tab, const SelfTabState(status: SelfTabStatus.loading)));
    final result = await _fetchTab(tab);
    // The screen may have been popped (cubit closed) while awaiting.
    if (isClosed) return;
    emit(
      state.withTab(
        tab,
        result.fold(
          (failure) => const SelfTabState(status: SelfTabStatus.error),
          (page) => SelfTabState(
            status: SelfTabStatus.ready,
            videos: page.items,
            nextCursor: page.nextCursor,
          ),
        ),
      ),
    );
  }

  /// Adds the next page to [tab], if there is one.
  Future<void> loadMoreOf(SelfTab tab) async {
    final current = state.tab(tab);
    final cursor = current?.nextCursor;
    if (current == null || cursor == null || current.loadingMore) return;
    SelfTabState shown({bool loadingMore = false, bool failed = false}) =>
        SelfTabState(
          status: SelfTabStatus.ready,
          videos: current.videos,
          nextCursor: cursor,
          loadingMore: loadingMore,
          loadMoreFailed: failed,
        );
    emit(state.withTab(tab, shown(loadingMore: true)));
    final result = await _fetchTab(tab, cursor: cursor);
    if (isClosed) return;
    emit(
      state.withTab(
        tab,
        result.fold((failure) => shown(failed: true), (page) {
          final ids = {for (final video in current.videos) video.id};
          return SelfTabState(
            status: SelfTabStatus.ready,
            videos: [
              ...current.videos,
              ...page.items.where((video) => ids.add(video.id)),
            ],
            nextCursor: page.nextCursor,
          );
        }),
      ),
    );
  }

  Future<Either<Failure, ReelsPage>> _fetchTab(SelfTab tab, {String? cursor}) =>
      switch (tab) {
        SelfTab.liked => _repository.fetchLiked(cursor: cursor),
        SelfTab.saved => _repository.fetchSaved(cursor: cursor),
        SelfTab.reposted => _repository.fetchReposted(
          userId: state.profile?.id,
          cursor: cursor,
        ),
      };

  /// v3 (FR-067): owner-only, any status. Removes the item from the own
  /// grid on success; caller (the UI) surfaces failure as a non-intrusive
  /// notice per FR-037's pattern.
  Future<bool> deleteReel(String reelId) async {
    final profile = state.profile;
    if (profile == null) return false;
    final result = await _repository.deleteReel(reelId);
    return result.fold((_) => false, (_) {
      // The screen may have been popped (cubit closed) while awaiting.
      if (isClosed) return true;
      emit(
        state.copyWith(
          profile: profile.copyWith(
            videos: profile.videos.where((v) => v.id != reelId).toList(),
          ),
        ),
      );
      return true;
    });
  }
}
