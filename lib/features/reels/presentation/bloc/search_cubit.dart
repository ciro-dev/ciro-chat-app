import 'dart:async';
import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:injectable/injectable.dart';
import 'package:ciro_chat_app/features/reels/domain/entities/reel.dart';
import 'package:ciro_chat_app/features/reels/domain/entities/search_user.dart';
import 'package:ciro_chat_app/features/reels/domain/repositories/reels_repository.dart';

enum SearchStatus { idle, loading, ready, error }

class SearchState extends Equatable {
  const SearchState({
    this.status = SearchStatus.idle,
    this.query = '',
    this.videos = const [],
    this.users = const [],
    this.videosCursor,
    this.usersCursor,
    this.loadingMoreVideos = false,
    this.moreVideosFailed = false,
    this.loadingMoreUsers = false,
  });

  final SearchStatus status;
  final String query;
  final List<Reel> videos;
  final List<SearchUser> users;

  /// Null when all results are here.
  final String? videosCursor;
  final String? usersCursor;
  final bool loadingMoreVideos;
  final bool moreVideosFailed;
  final bool loadingMoreUsers;

  SearchState copyWith({
    SearchStatus? status,
    String? query,
    List<Reel>? videos,
    List<SearchUser>? users,
    String? Function()? videosCursor,
    String? Function()? usersCursor,
    bool? loadingMoreVideos,
    bool? moreVideosFailed,
    bool? loadingMoreUsers,
  }) {
    return SearchState(
      status: status ?? this.status,
      query: query ?? this.query,
      videos: videos ?? this.videos,
      users: users ?? this.users,
      videosCursor: videosCursor == null ? this.videosCursor : videosCursor(),
      usersCursor: usersCursor == null ? this.usersCursor : usersCursor(),
      loadingMoreVideos: loadingMoreVideos ?? this.loadingMoreVideos,
      moreVideosFailed: moreVideosFailed ?? this.moreVideosFailed,
      loadingMoreUsers: loadingMoreUsers ?? this.loadingMoreUsers,
    );
  }

  @override
  List<Object?> get props => [
    status,
    query,
    videos,
    users,
    videosCursor,
    usersCursor,
    loadingMoreVideos,
    moreVideosFailed,
    loadingMoreUsers,
  ];
}

/// FR-057: searches reels by hashtag substring and users by name/ciroId
/// substring in parallel. Debounced 350 ms; stale responses (superseded by a
/// newer query before they return) are dropped via a query token.
@injectable
class SearchCubit extends Cubit<SearchState> {
  SearchCubit(this._repository) : super(const SearchState());

  final ReelsRepository _repository;
  Timer? _debounce;
  int _queryToken = 0;

  void search(String rawQuery) {
    _debounce?.cancel();
    // From here the old answer is stale, also when the box is empty now.
    _queryToken++;
    final query = rawQuery.trim();
    if (query.isEmpty) {
      emit(const SearchState());
      return;
    }
    _debounce = Timer(
      const Duration(milliseconds: 350),
      () => _runSearch(query),
    );
  }

  Future<void> _runSearch(String query) async {
    final token = ++_queryToken;
    emit(state.copyWith(status: SearchStatus.loading, query: query));

    final videosFuture = _repository.searchReels(query);
    final usersFuture = _repository.searchUsers(query);
    final videosResult = await videosFuture;
    final usersResult = await usersFuture;
    if (token != _queryToken || isClosed) return;

    final videos = videosResult.toNullable();
    final users = usersResult.toNullable();

    emit(
      SearchState(
        status: videos == null && users == null
            ? SearchStatus.error
            : SearchStatus.ready,
        query: query,
        videos: videos?.items ?? const [],
        users: users?.items ?? const [],
        videosCursor: videos?.nextCursor,
        usersCursor: users?.nextCursor,
      ),
    );
  }

  /// Adds the next page of videos, if there is one.
  Future<void> loadMoreVideos() async {
    final cursor = state.videosCursor;
    if (cursor == null ||
        state.loadingMoreVideos ||
        state.status != SearchStatus.ready) {
      return;
    }
    final token = _queryToken;
    emit(state.copyWith(loadingMoreVideos: true, moreVideosFailed: false));
    final result = await _repository.searchReels(state.query, cursor: cursor);
    if (token != _queryToken || isClosed) return;
    emit(
      result.fold(
        (_) => state.copyWith(loadingMoreVideos: false, moreVideosFailed: true),
        (page) {
          final ids = {for (final video in state.videos) video.id};
          return state.copyWith(
            videos: [
              ...state.videos,
              ...page.items.where((video) => ids.add(video.id)),
            ],
            videosCursor: () => page.nextCursor,
            loadingMoreVideos: false,
          );
        },
      ),
    );
  }

  /// Adds the next page of people, if there is one. After a failure the user
  /// can ask again.
  Future<void> loadMoreUsers() async {
    final cursor = state.usersCursor;
    if (cursor == null ||
        state.loadingMoreUsers ||
        state.status != SearchStatus.ready) {
      return;
    }
    final token = _queryToken;
    emit(state.copyWith(loadingMoreUsers: true));
    final result = await _repository.searchUsers(state.query, cursor: cursor);
    if (token != _queryToken || isClosed) return;
    emit(
      result.fold((_) => state.copyWith(loadingMoreUsers: false), (page) {
        final ids = {for (final user in state.users) user.id};
        return state.copyWith(
          users: [
            ...state.users,
            ...page.items.where((user) => ids.add(user.id)),
          ],
          usersCursor: () => page.nextCursor,
          loadingMoreUsers: false,
        );
      }),
    );
  }

  @override
  Future<void> close() {
    _debounce?.cancel();
    return super.close();
  }
}
