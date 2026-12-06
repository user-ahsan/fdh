import 'dart:async';

/// A lifecycle safe broadcast emitter for realtime status events.
///
/// This class exists because of a fatal crash seen in production on
/// 6 Dec 2026: "Bad state: Cannot add new events after calling close".
/// The old realtime service closed its status StreamController inside
/// dispose, then a reconnect timer or a channel callback added an event
/// to the closed controller. Every public method here is safe to call
/// after close, and dispose is idempotent.
class RealtimeStatusEmitter<T> {
  RealtimeStatusEmitter() : _controller = StreamController<T>.broadcast();

  StreamController<T> _controller;
  bool _isDisposed = false;
  bool _isClosed = false;

  /// True once [dispose] has run. Events added after this point are
  /// dropped instead of throwing.
  bool get isDisposed => _isDisposed;

  /// True once the underlying controller is closed.
  bool get isClosed => _isClosed;

  /// Stream of emitted events. Safe to listen to after dispose, it
  /// simply never emits again.
  Stream<T> get stream => _controller.stream;

  /// Adds [event] to the stream. Never throws. If the emitter is
  /// closed or disposed the event is dropped and false is returned.
  bool emit(T event) {
    if (_isDisposed || _isClosed || _controller.isClosed) {
      return false;
    }
    _controller.add(event);
    return true;
  }

  /// Adds [error] to the stream. Never throws. Dropped after close.
  bool emitError(Object error, [StackTrace? stackTrace]) {
    if (_isDisposed || _isClosed || _controller.isClosed) {
      return false;
    }
    _controller.addError(error, stackTrace ?? StackTrace.current);
    return true;
  }

  /// Reopens the emitter after [dispose] so a service can be
  /// re-initialized (hot restart path, manual reconnect). Returns
  /// false when the emitter was never disposed.
  bool reopen() {
    if (!_isDisposed) {
      return false;
    }
    _controller = StreamController<T>.broadcast();
    _isDisposed = false;
    _isClosed = false;
    return true;
  }

  /// Closes the underlying controller. Idempotent: calling it twice,
  /// or calling it after [dispose], never throws.
  Future<void> close() async {
    if (_isClosed) {
      return;
    }
    _isClosed = true;
    if (!_controller.isClosed) {
      await _controller.close();
    }
  }

  /// Fully disposes the emitter. Idempotent and never throws, even
  /// when called concurrently or repeatedly.
  Future<void> dispose() async {
    if (_isDisposed) {
      return;
    }
    _isDisposed = true;
    await close();
  }
}

/// Guards a [StreamSubscription] so cancelling it twice, or cancelling
/// it after it was already cancelled, never throws.
class SafeSubscription {
  SafeSubscription(this._subscription);

  StreamSubscription<dynamic>? _subscription;
  bool _cancelled = false;

  bool get isCancelled => _cancelled;

  Future<void> cancel() async {
    if (_cancelled) {
      return;
    }
    _cancelled = true;
    final sub = _subscription;
    _subscription = null;
    if (sub != null) {
      await sub.cancel();
    }
  }
}
