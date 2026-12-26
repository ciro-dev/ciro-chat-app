import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ciro_chat_app/features/reels/presentation/widgets/load_more_tail.dart';

void main() {
  late int asked;

  Widget list({required int items, String cursor = '1', bool failed = false}) =>
      MaterialApp(
        home: Material(
          child: CustomScrollView(
            slivers: [
              SliverList.builder(
                itemCount: items,
                itemBuilder: (_, _) => const SizedBox(height: 100),
              ),
              SliverLoadMoreTail(
                cursor: cursor,
                failed: failed,
                onLoadMore: () => asked++,
              ),
            ],
          ),
        ),
      );

  setUp(() => asked = 0);

  testWidgets('asks for the next page only near the end', (tester) async {
    await tester.pumpWidget(list(items: 50));
    expect(asked, 0);
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -5000));
    await tester.pump();
    expect(asked, 1);
  });

  testWidgets('waits below a grid too', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Material(
          child: CustomScrollView(
            slivers: [
              SliverGrid.count(
                crossAxisCount: 3,
                children: List.filled(60, const SizedBox()),
              ),
              SliverLoadMoreTail(
                cursor: '1',
                failed: false,
                onLoadMore: () => asked++,
              ),
            ],
          ),
        ),
      ),
    );
    expect(asked, 0);
  });

  testWidgets('waits below a ListView.builder', (tester) async {
    Widget list(int items) => MaterialApp(
      home: Material(
        child: ListView.builder(
          itemCount: items + 1,
          itemBuilder: (_, index) => index == items
              ? LoadMoreTail(
                  cursor: '$items',
                  failed: false,
                  onLoadMore: () => asked++,
                )
              : const SizedBox(height: 100),
        ),
      ),
    );
    await tester.pumpWidget(list(50));
    expect(asked, 0);
    await tester.pumpWidget(list(3));
    expect(asked, 1);
  });

  testWidgets('goes on after an empty page', (tester) async {
    await tester.pumpWidget(list(items: 0));
    await tester.pumpWidget(list(items: 0));
    expect(asked, 1);
    await tester.pumpWidget(list(items: 0, cursor: '2'));
    expect(asked, 2);
  });

  testWidgets('waits for a tap after a failure', (tester) async {
    await tester.pumpWidget(list(items: 0));
    await tester.pumpWidget(list(items: 0, failed: true));
    await tester.pump();
    expect(asked, 1);
    await tester.tap(find.byType(TextButton));
    expect(asked, 2);
  });
}
