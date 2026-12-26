import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

/// The last row of a list that has another page. It asks for that page when it
/// comes near the screen: put it in a `ListView.builder`, or use
/// [SliverLoadMoreTail] between slivers.
///
/// After a failure it waits for a tap, so a phone without a connection does
/// not ask again and again.
class LoadMoreTail extends StatefulWidget {
  /// Each [cursor] has its own key: the next page gets a new tail, also when
  /// this page was empty.
  LoadMoreTail({
    required String cursor,
    required this.failed,
    required this.onLoadMore,
  }) : super(key: ValueKey(cursor));

  final bool failed;
  final VoidCallback onLoadMore;

  @override
  State<LoadMoreTail> createState() => _LoadMoreTailState();
}

class _LoadMoreTailState extends State<LoadMoreTail> {
  @override
  void initState() {
    super.initState();
    if (widget.failed) return;
    // After the frame: a cubit may not change its state during a build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) widget.onLoadMore();
    });
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(16),
    child: Center(
      child: widget.failed
          ? TextButton(
              onPressed: widget.onLoadMore,
              child: Text('reels.retry'.tr()),
            )
          : const CircularProgressIndicator(),
    ),
  );
}

/// [LoadMoreTail] for a `CustomScrollView`. A sliver builds its first child
/// also when it is far below the screen, and the tail would then load all pages
/// at once, so this one waits until the scroll view gets here.
class SliverLoadMoreTail extends StatelessWidget {
  const SliverLoadMoreTail({
    super.key,
    required this.cursor,
    required this.failed,
    required this.onLoadMore,
  });

  final String cursor;
  final bool failed;
  final VoidCallback onLoadMore;

  @override
  Widget build(BuildContext context) => SliverLayoutBuilder(
    builder: (context, constraints) => SliverToBoxAdapter(
      child: constraints.remainingCacheExtent > 0
          ? LoadMoreTail(cursor: cursor, failed: failed, onLoadMore: onLoadMore)
          : const SizedBox(height: 68),
    ),
  );
}
