import 'dart:async';

import 'package:ciro_chat_app/features/ciro_fuel/data/ocr/frame_gate.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('allows one frame in flight and drops the rest, never queues', () {
    fakeAsync((async) {
      final gate = FrameGate(clock: () => async.elapsed);
      final job = Completer<void>();
      var started = 0;
      gate.run(() {
        started++;
        return job.future;
      });
      async.elapse(const Duration(seconds: 1));
      Future<void>? second;
      var secondRan = false;
      second = gate.run(() async => secondRan = true);
      async.flushMicrotasks();
      expect(started, 1);
      expect(secondRan, isFalse, reason: 'busy: dropped');
      job.complete();
      async.flushMicrotasks();
      // The dropped frame is gone for good: nothing runs after release.
      async.elapse(const Duration(seconds: 1));
      expect(secondRan, isFalse);
      expect(second, isNotNull);
    });
  });

  test('requires 200 ms between frame starts', () {
    fakeAsync((async) {
      final gate = FrameGate(clock: () => async.elapsed);
      expect(gate.tryAcquire(), isTrue);
      gate.release();
      async.elapse(const Duration(milliseconds: 199));
      expect(gate.tryAcquire(), isFalse);
      async.elapse(const Duration(milliseconds: 1));
      expect(gate.tryAcquire(), isTrue);
    });
  });

  test('the interval counts from the start of the previous frame', () {
    fakeAsync((async) {
      final gate = FrameGate(clock: () => async.elapsed);
      expect(gate.tryAcquire(), isTrue);
      async.elapse(const Duration(milliseconds: 500)); // slow frame
      gate.release();
      expect(
        gate.tryAcquire(),
        isTrue,
        reason: '500 ms since the last start, so no extra wait',
      );
    });
  });

  test('a busy gate drops frames even when the interval has passed', () {
    fakeAsync((async) {
      final gate = FrameGate(clock: () => async.elapsed);
      expect(gate.tryAcquire(), isTrue);
      async.elapse(const Duration(seconds: 5));
      expect(gate.tryAcquire(), isFalse);
    });
  });

  test('the gate is released after an error', () {
    fakeAsync((async) {
      final gate = FrameGate(clock: () => async.elapsed);
      Object? caught;
      gate.run<void>(() async => throw StateError('boom')).catchError((e) {
        caught = e;
      });
      async.flushMicrotasks();
      expect(caught, isA<StateError>());
      expect(gate.isBusy, isFalse);
      async.elapse(const Duration(milliseconds: 200));
      expect(gate.tryAcquire(), isTrue);
    });
  });

  test('reset clears busy and the last start', () {
    final gate = FrameGate(clock: () => Duration.zero);
    expect(gate.tryAcquire(), isTrue);
    gate.reset();
    expect(gate.tryAcquire(), isTrue);
  });
}
