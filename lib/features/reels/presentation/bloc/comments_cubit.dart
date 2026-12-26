import 'package:bloc/bloc.dart';
import 'package:equatable/equatable.dart';
import 'package:injectable/injectable.dart';
import 'package:ciro_chat_app/features/reels/domain/entities/reel_comment.dart';
import 'package:ciro_chat_app/features/reels/domain/repositories/reels_repository.dart';
import 'reels_interaction_cubit.dart';

enum CommentsStatus { initial, loading, ready, error }

class CommentsState extends Equatable {
  const CommentsState({
    this.status = CommentsStatus.initial,
    this.comments = const [],
    this.nextCursor,
    this.loadingMore = false,
    this.loadMoreFailed = false,
    this.posting = false,
    this.postError = false,
  });

  final CommentsStatus status;
  final List<ReelComment> comments;

  /// Null when all comments are here.
  final String? nextCursor;
  final bool loadingMore;
  final bool loadMoreFailed;
  final bool posting;
  final bool postError;

  CommentsState copyWith({
    CommentsStatus? status,
    List<ReelComment>? comments,
    String? nextCursor,
    bool clearNextCursor = false,
    bool? loadingMore,
    bool? loadMoreFailed,
    bool? posting,
    bool? postError,
  }) {
    return CommentsState(
      status: status ?? this.status,
      comments: comments ?? this.comments,
      nextCursor: clearNextCursor ? null : (nextCursor ?? this.nextCursor),
      loadingMore: loadingMore ?? this.loadingMore,
      loadMoreFailed: loadMoreFailed ?? this.loadMoreFailed,
      posting: posting ?? this.posting,
      postError: postError ?? false,
    );
  }

  @override
  List<Object?> get props => [
    status,
    comments,
    nextCursor,
    loadingMore,
    loadMoreFailed,
    posting,
    postError,
  ];
}

/// Per-sheet lifecycle: created when the comment bottom sheet opens, closed
/// (and disposed) when it closes (FR-019/FR-020) — unlike the session-scoped
/// feed/interaction singletons, this is `@injectable` (a fresh instance per
/// sheet open).
@injectable
class CommentsCubit extends Cubit<CommentsState> {
  CommentsCubit(this._repository, this._interactionCubit)
    : super(const CommentsState());

  final ReelsRepository _repository;
  final ReelsInteractionCubit _interactionCubit;

  String? _reelId;

  /// Grows with each [load]; an answer that was asked for before is too old.
  int _load = 0;

  Future<void> load(String reelId) async {
    _reelId = reelId;
    final load = ++_load;
    emit(state.copyWith(status: CommentsStatus.loading));
    final result = await _repository.fetchComments(reelId);
    result.fold(
      (failure) {
        if (isClosed || load != _load) return;
        emit(state.copyWith(status: CommentsStatus.error));
      },
      (page) {
        // Also when the sheet is closed: the reel behind it shows this number.
        _interactionCubit.setCommentCount(reelId, page.commentsCount);
        if (isClosed || load != _load) return;
        emit(
          state.copyWith(
            status: CommentsStatus.ready,
            comments: page.items,
            nextCursor: page.nextCursor,
            clearNextCursor: page.nextCursor == null,
            loadingMore: false,
            loadMoreFailed: false,
          ),
        );
      },
    );
  }

  /// Adds the next page of comments, if there is one.
  Future<void> loadMore() async {
    final reelId = _reelId;
    final cursor = state.nextCursor;
    if (reelId == null ||
        cursor == null ||
        state.loadingMore ||
        state.status != CommentsStatus.ready) {
      return;
    }
    final load = _load;
    emit(state.copyWith(loadingMore: true, loadMoreFailed: false));
    final result = await _repository.fetchComments(reelId, cursor: cursor);
    if (isClosed || load != _load) return;
    result.fold(
      (_) => emit(state.copyWith(loadingMore: false, loadMoreFailed: true)),
      (page) {
        // A comment that was posted meanwhile moves the others one place on,
        // so the page can start with one that is already here.
        final shown = {for (final comment in state.comments) comment.id};
        emit(
          state.copyWith(
            comments: [
              ...state.comments,
              ...page.items.where((comment) => shown.add(comment.id)),
            ],
            nextCursor: page.nextCursor,
            clearNextCursor: page.nextCursor == null,
            loadingMore: false,
          ),
        );
      },
    );
  }

  /// Reads the comments again, for example after the user blocked a person:
  /// the server leaves out what a blocked person wrote.
  Future<void> reload() async {
    if (_reelId case final reelId?) await load(reelId);
  }

  /// False when the comment did not reach the server.
  Future<bool> post(String text) async {
    final reelId = _reelId;
    final trimmed = text.trim();
    if (reelId == null || trimmed.isEmpty) return false;
    emit(state.copyWith(posting: true, postError: false));
    final result = await _repository.postComment(reelId, trimmed);
    result.fold(
      (failure) {
        if (isClosed) return;
        emit(state.copyWith(posting: false, postError: true));
      },
      (result) {
        _interactionCubit.setCommentCount(reelId, result.commentsCount);
        if (isClosed) return;
        emit(
          state.copyWith(
            posting: false,
            comments: [result.comment, ...state.comments],
          ),
        );
      },
    );
    return result.isRight();
  }
}
