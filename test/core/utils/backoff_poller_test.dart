import 'package:ciro_chat_app/core/utils/backoff_poller.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('delays are 2, 2, 3, 5, 8, 8 seconds', () {
    fakeAsync((async) {
      final at = <int>[];
      final poller = BackoffPoller(
        poll: () async {
          at.add(async.elapsed.inSeconds);
          return false;
        },
      )..start();
      async.elapse(const Duration(seconds: 40));
      poller.dispose();
      expect(at.take(6).toList(), [2, 4, 7, 12, 20, 28]);
    });
  });

  test(
    'no gap between two polls is longer than 8 seconds, however long it runs',
    () {
      fakeAsync((async) {
        final at = <int>[];
        final poller = BackoffPoller(
          poll: () async {
            at.add(async.elapsed.inSeconds);
            return false;
          },
        )..start();
        async.elapse(const Duration(minutes: 10));
        poller.dispose();
        for (var i = 1; i < at.length; i++) {
          expect(at[i] - at[i - 1], lessThanOrEqualTo(8));
        }
        expect(at.length, greaterThan(70));
      });
    },
  );

  test('it stops on a terminal result', () {
    fakeAsync((async) {
      var calls = 0;
      final poller = BackoffPoller(poll: () async => ++calls == 3)..start();
      async.elapse(const Duration(minutes: 1));
      expect(calls, 3);
      expect(poller.isRunning, isFalse);
      poller.dispose();
    });
  });

  test('pause stops the ticks and resume polls at once', () {
    fakeAsync((async) {
      var calls = 0;
      final poller = BackoffPoller(
        poll: () async {
          calls++;
          return false;
        },
      )..start();
      async.elapse(const Duration(seconds: 3));
      expect(calls, 1);
      poller.pause();
      async.elapse(const Duration(minutes: 1));
      expect(calls, 1);
      poller.resume();
      async.flushMicrotasks();
      expect(calls, 2);
      poller.dispose();
    });
  });

  test('dispose cancels it', () {
    fakeAsync((async) {
      var calls = 0;
      final poller = BackoffPoller(
        poll: () async {
          calls++;
          return false;
        },
      )..start();
      poller.dispose();
      async.elapse(const Duration(minutes: 1));
      expect(calls, 0);
    });
  });

  test('a throwing poll does not stop the poller', () {
    fakeAsync((async) {
      var calls = 0;
      final poller = BackoffPoller(
        poll: () async {
          calls++;
          throw StateError('x');
        },
      )..start();
      async.elapse(const Duration(seconds: 20));
      expect(calls, greaterThan(2));
      poller.dispose();
    });
  });
}
