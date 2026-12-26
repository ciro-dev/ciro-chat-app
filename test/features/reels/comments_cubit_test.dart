import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:fpdart/fpdart.dart';
import 'package:mocktail/mocktail.dart';
import 'package:ciro_chat_app/core/error/failures.dart';
import 'package:ciro_chat_app/features/reels/domain/entities/reel_comment.dart';
import 'package:ciro_chat_app/features/reels/domain/repositories/reels_repository.dart';
import 'package:ciro_chat_app/features/reels/presentation/bloc/comments_cubit.dart';
import 'package:ciro_chat_app/features/reels/presentation/bloc/reels_interaction_cubit.dart';

class _MockRepository extends Mock implements ReelsRepository {}

typedef _Page = ({
  List<ReelComment> items,
  String? nextCursor,
  int commentsCount,
});

ReelComment _comment(String id) => ReelComment(
  id: id,
  authorId: 'u1',
  authorName: 'U',
  authorAvatarUrl: '',
  text: id,
  createdAt: DateTime(2026),
);

Either<Failure, _Page> _page(List<String> ids, String? cursor) => Right((
  items: ids.map(_comment).toList(),
  nextCursor: cursor,
  commentsCount: 9,
));

void main() {
  late _MockRepository repository;
  late ReelsInteractionCubit interactions;
  late CommentsCubit cubit;

  setUp(() {
    repository = _MockRepository();
    interactions = ReelsInteractionCubit(repository);
    cubit = CommentsCubit(repository, interactions);
  });

  List<String> shown() => cubit.state.comments.map((c) => c.id).toList();

  test('the sheet can close while the comments load', () async {
    final answer = Completer<Either<Failure, _Page>>();
    when(() => repository.fetchComments('r')).thenAnswer((_) => answer.future);
    final load = cubit.load('r');
    await cubit.close();
    answer.complete(_page(['a'], null));
    await load;
    expect(interactions.state.commentCounts['r'], 9);
  });

  test('the sheet can close while a comment is sent', () async {
    when(
      () => repository.fetchComments('r'),
    ).thenAnswer((_) async => _page([], null));
    final answer =
        Completer<
          Either<Failure, ({ReelComment comment, int commentsCount})>
        >();
    when(
      () => repository.postComment('r', 'hi'),
    ).thenAnswer((_) => answer.future);
    await cubit.load('r');
    final post = cubit.post('hi');
    await cubit.close();
    answer.complete(Right((comment: _comment('new'), commentsCount: 10)));
    expect(await post, isTrue);
    expect(interactions.state.commentCounts['r'], 10);
  });

  test(
    'the next page comes after the first, without a comment twice',
    () async {
      when(
        () => repository.fetchComments('r'),
      ).thenAnswer((_) async => _page(['a', 'b'], '2'));
      final answers = [
        Left<Failure, _Page>(ServerFailure('offline')),
        _page(['b', 'c'], null),
      ];
      when(
        () => repository.fetchComments('r', cursor: '2'),
      ).thenAnswer((_) async => answers.removeAt(0));
      await cubit.load('r');

      await cubit.loadMore();
      expect(cubit.state.loadMoreFailed, isTrue);
      expect(shown(), ['a', 'b']);

      await Future.wait([cubit.loadMore(), cubit.loadMore()]);
      expect(shown(), ['a', 'b', 'c']);
      expect(cubit.state.nextCursor, isNull);
      expect(cubit.state.loadMoreFailed, isFalse);
      verify(() => repository.fetchComments('r', cursor: '2')).called(2);
    },
  );

  test('a page that was asked for before a reload is dropped', () async {
    when(
      () => repository.fetchComments('r'),
    ).thenAnswer((_) async => _page(['a'], '1'));
    final answer = Completer<Either<Failure, _Page>>();
    when(
      () => repository.fetchComments('r', cursor: '1'),
    ).thenAnswer((_) => answer.future);
    await cubit.load('r');
    final more = cubit.loadMore();
    await cubit.reload();
    answer.complete(_page(['blocked'], null));
    await more;
    expect(shown(), ['a']);
    expect(cubit.state.loadingMore, isFalse);
  });
}
