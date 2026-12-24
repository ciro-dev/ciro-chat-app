import 'package:ciro_chat_app/core/routing/safe_pop.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';

class _Call extends StatefulWidget {
  const _Call();

  @override
  State<_Call> createState() => _CallState();
}

class _CallState extends State<_Call> with LeavesOnce {
  void end() => leave(fallback: '/');

  @override
  Widget build(BuildContext context) => const Scaffold(body: Text('call'));
}

void main() {
  late GoRouter router;

  Future<_CallState> pumpCall(
    WidgetTester tester, {
    String at = '/chat',
  }) async {
    router = GoRouter(
      initialLocation: at,
      routes: [
        for (final name in ['', 'chat', 'buy'])
          GoRoute(
            path: '/$name',
            builder: (_, _) => Scaffold(body: Text('/$name')),
          ),
        GoRoute(path: '/call', builder: (_, _) => const _Call()),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    if (at != '/call') router.push('/call');
    await tester.pumpAndSettle();
    return tester.state<_CallState>(find.byType(_Call));
  }

  testWidgets('a call that ends twice closes one screen', (tester) async {
    final call = await pumpCall(tester);
    call
      ..end()
      ..end();
    await tester.pump();
    call.end();
    await tester.pumpAndSettle();
    expect(find.text('/chat'), findsOneWidget);
  });

  testWidgets('a call that ends during a purchase leaves it open', (
    tester,
  ) async {
    final call = await pumpCall(tester);
    router.push('/buy');
    await tester.pumpAndSettle();
    call.end();
    await tester.pumpAndSettle();
    expect(find.text('/buy'), findsOneWidget);

    router.pop();
    await tester.pumpAndSettle();
    expect(find.text('/chat'), findsOneWidget);
    expect(find.byType(_Call), findsNothing);
  });

  testWidgets('a sheet over the call closes with it', (tester) async {
    final call = await pumpCall(tester);
    showModalBottomSheet<void>(
      context: call.context,
      builder: (_) => const Text('sheet'),
    );
    await tester.pumpAndSettle();
    call.end();
    await tester.pumpAndSettle();
    expect(find.text('sheet'), findsNothing);
    expect(find.text('/chat'), findsOneWidget);
  });

  testWidgets('with nothing under it, the call goes to the fallback', (
    tester,
  ) async {
    final call = await pumpCall(tester, at: '/call');
    call.end();
    await tester.pumpAndSettle();
    expect(find.text('/'), findsOneWidget);
  });
}
