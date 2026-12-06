import 'dart:async';

import 'package:fdh/shared/services/realtime/realtime_status_emitter.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('RealtimeStatusEmitter, close then add (Sentry crash regression)',
      () {
    test('emit after close returns false and never throws', () async {
      final emitter = RealtimeStatusEmitter<String>();
      await emitter.close();
      expect(() => emitter.emit('after close'), returnsNormally);
      expect(emitter.emit('after close'), isFalse);
    });

    test('emit after dispose returns false and never throws', () async {
      final emitter = RealtimeStatusEmitter<String>();
      await emitter.dispose();
      expect(emitter.emit('after dispose'), isFalse);
      expect(() => emitter.emit('after dispose'), returnsNormally);
    });

    test('emitError after close returns false and never throws', () async {
      final emitter = RealtimeStatusEmitter<String>();
      await emitter.close();
      expect(emitter.emitError(StateError('boom')), isFalse);
    });

    test('events emitted before close are delivered, events after are dropped',
        () async {
      final emitter = RealtimeStatusEmitter<String>();
      final received = <String>[];
      emitter.stream.listen(received.add);
      emitter.emit('one');
      emitter.emit('two');
      await emitter.close();
      emitter.emit('three');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(received, ['one', 'two']);
    });

    test('double close never throws', () async {
      final emitter = RealtimeStatusEmitter<String>();
      await emitter.close();
      await expectLater(emitter.close(), completes);
      expect(emitter.isClosed, isTrue);
    });

    test('double dispose never throws', () async {
      final emitter = RealtimeStatusEmitter<String>();
      await emitter.dispose();
      await expectLater(emitter.dispose(), completes);
      expect(emitter.isDisposed, isTrue);
      expect(emitter.isClosed, isTrue);
    });

    test('dispose then close never throws', () async {
      final emitter = RealtimeStatusEmitter<String>();
      await emitter.dispose();
      await expectLater(emitter.close(), completes);
    });

    test('close then dispose never throws', () async {
      final emitter = RealtimeStatusEmitter<String>();
      await emitter.close();
      await expectLater(emitter.dispose(), completes);
      expect(emitter.isDisposed, isTrue);
    });

    test('concurrent dispose calls never throw', () async {
      final emitter = RealtimeStatusEmitter<String>();
      await Future.wait([
        emitter.dispose(),
        emitter.dispose(),
        emitter.dispose(),
      ]);
      expect(emitter.isDisposed, isTrue);
    });

    test('concurrent close calls never throw', () async {
      final emitter = RealtimeStatusEmitter<String>();
      await Future.wait([emitter.close(), emitter.close()]);
      expect(emitter.isClosed, isTrue);
    });
  });

  group('RealtimeStatusEmitter, resubscribe after dispose', () {
    test('reopen after dispose lets events flow again', () async {
      final emitter = RealtimeStatusEmitter<String>();
      await emitter.dispose();
      expect(emitter.reopen(), isTrue);
      final received = <String>[];
      emitter.stream.listen(received.add);
      expect(emitter.emit('again'), isTrue);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(received, ['again']);
    });

    test('reopen on a live emitter returns false', () {
      final emitter = RealtimeStatusEmitter<String>();
      expect(emitter.reopen(), isFalse);
    });

    test('dispose, reopen, dispose cycle works repeatedly', () async {
      final emitter = RealtimeStatusEmitter<String>();
      for (var i = 0; i < 5; i++) {
        await emitter.dispose();
        expect(emitter.isDisposed, isTrue);
        expect(emitter.reopen(), isTrue);
        expect(emitter.isDisposed, isFalse);
        expect(emitter.emit('cycle $i'), isTrue);
      }
      await emitter.dispose();
    });

    test('hot restart path: dispose, reopen, emit, close, reopen, emit',
        () async {
      final emitter = RealtimeStatusEmitter<int>();
      final received = <int>[];
      await emitter.dispose();
      emitter.reopen();
      emitter.stream.listen(received.add);
      emitter.emit(1);
      await emitter.close();
      emitter.emit(2);
      expect(emitter.reopen(), isFalse);
      await emitter.dispose();
      emitter.reopen();
      emitter.stream.listen(received.add);
      emitter.emit(3);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(received, [1, 3]);
    });

    test('stream can be listened to after dispose without throwing',
        () async {
      final emitter = RealtimeStatusEmitter<String>();
      await emitter.dispose();
      expect(() => emitter.stream.listen((_) {}), returnsNormally);
    });
  });

  group('RealtimeStatusEmitter, rapid dispose and resubscribe', () {
    test('rapid dispose and reopen loop never throws', () async {
      final emitter = RealtimeStatusEmitter<int>();
      for (var i = 0; i < 50; i++) {
        await emitter.dispose();
        emitter.reopen();
        emitter.emit(i);
      }
      expect(emitter.isDisposed, isFalse);
      await emitter.dispose();
    });

    test('emits during a dispose race are dropped, never throw', () async {
      final emitter = RealtimeStatusEmitter<int>();
      final futures = <Future<void>>[];
      for (var i = 0; i < 20; i++) {
        futures.add(Future(() {
          emitter.emit(i);
        }));
        futures.add(emitter.dispose());
        futures.add(Future(() {
          emitter.reopen();
        }));
      }
      await Future.wait(futures);
      await emitter.dispose();
    });

    test('many listeners all receive events', () async {
      final emitter = RealtimeStatusEmitter<String>();
      final counts = <int>[0, 0, 0];
      for (var i = 0; i < 3; i++) {
        emitter.stream.listen((_) {
          counts[i]++;
        });
      }
      emitter.emit('hello');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(counts, [1, 1, 1]);
      await emitter.dispose();
    });

    test('late listener after some events only sees later events',
        () async {
      final emitter = RealtimeStatusEmitter<String>();
      emitter.emit('early');
      final received = <String>[];
      emitter.stream.listen(received.add);
      emitter.emit('late');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(received, ['late']);
      await emitter.dispose();
    });
  });

  group('SafeSubscription', () {
    test('cancel twice never throws', () async {
      final controller = StreamController<int>();
      final sub = SafeSubscription(controller.stream.listen((_) {}));
      await sub.cancel();
      await expectLater(sub.cancel(), completes);
      expect(sub.isCancelled, isTrue);
      await controller.close();
    });

    test('concurrent cancels never throw', () async {
      final controller = StreamController<int>();
      final sub = SafeSubscription(controller.stream.listen((_) {}));
      await Future.wait([sub.cancel(), sub.cancel(), sub.cancel()]);
      expect(sub.isCancelled, isTrue);
      await controller.close();
    });

    test('cancel stops delivery', () async {
      final controller = StreamController<int>();
      var received = 0;
      final sub = SafeSubscription(
        controller.stream.listen((_) {
          received++;
        }),
      );
      controller.add(1);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      await sub.cancel();
      controller.add(2);
      await Future<void>.delayed(const Duration(milliseconds: 10));
      expect(received, 1);
      await controller.close();
    });
  });
}
