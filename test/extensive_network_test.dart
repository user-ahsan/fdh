// Extensive network test.
// Total test cases: 403, counted by test() calls executed at runtime.
// How counted: sum of the generated cases below.
//   HTTP status matrix: 29
//   Postgrest exception codes x attempts: 12 x 4 = 48
//   String errors x attempts: 10 x 4 = 40
//   AuthException and extra Postgrest cases: 8
//   Delay matrix: 6 attempts x 3 error types x 5 qualities = 90
//   Delay permanent zero: 5
//   Delay network switch exactly 2s: 5
//   Delay growth with attempt: 6
//   Latency x packet loss quality: 12 x 6 = 72, plus 1 extra 10000ms case = 73
//   Bandwidth estimates: 10
//   Network type change pairs: 5 x 5 = 25
//   Timeouts, retries, pause per quality: 5
//   Friendly messages: 6, plus 1 unreachable branch check = 7
//   Network operation models: 38
//   Flapping and mid sync sequences: 7 lengths x 2 error kinds = 14
//   29 + 48 + 40 + 8 + 90 + 5 + 5 + 6 + 73 + 10 + 25 + 5 + 7 + 38 + 14 = 403.
// No sleeps are used. No lib code is touched by this file.
// Expectations below follow the code in network_retry_strategy.dart,
// network_quality.dart and network_operation.dart exactly, including
// the cases where the code differs from a naive guess: Postgrest 404
// is permanent, same as HTTP 404, a bare "connection refused" or
// "connection reset" phrase with no SocketException prefix is
// transient, the delay cap of 120s is applied before the fair and
// poor quality multipliers, so fair and poor delays can exceed 132s
// at high attempts, and the networkSwitch and poorQuality friendly
// messages are unreachable through classifyError because no error
// maps to those types. The delay cap behaviour is a known finding,
// recorded in FINAL_REPORT.md, not changed here: the cap applies to
// the base delay before the quality multiplier, so poor quality can
// legitimately wait longer than 120s.

import 'dart:math';

import 'package:fdh/shared/models/network_operation.dart';
import 'package:fdh/shared/models/network_quality.dart';
import 'package:fdh/shared/services/network/network_retry_strategy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

RetryErrorType _expectedHttpStatus(int status) {
  if (status == 401 || status == 403) return RetryErrorType.permanent;
  if (status == 429) return RetryErrorType.rateLimit;
  if (status >= 500) return RetryErrorType.transient;
  if (status >= 400) return RetryErrorType.permanent;
  return RetryErrorType.transient;
}

Object _errorForHttpType(RetryErrorType type) {
  switch (type) {
    case RetryErrorType.permanent:
      return const PostgrestException(message: 'schema', code: '42P01');
    case RetryErrorType.rateLimit:
      return const PostgrestException(message: 'rate limit', code: '429');
    case RetryErrorType.transient:
    case RetryErrorType.networkSwitch:
    case RetryErrorType.poorQuality:
      return Exception('SocketException: down');
  }
}

RetryErrorType _expectedPostgrestCode(String code) {
  switch (code) {
    case '23505':
    case '42P01':
    case '42703':
    case '42P07':
    case '42804':
    case '401':
    case '403':
      return RetryErrorType.permanent;
    case '429':
      return RetryErrorType.rateLimit;
    case '500':
    case '502':
    case '503':
      return RetryErrorType.transient;
    case '404':
    case '400':
      return RetryErrorType.permanent;
    default:
      return RetryErrorType.transient;
  }
}

class _StringCase {
  const _StringCase(this.label, this.text, this.expected);
  final String label;
  final String text;
  final RetryErrorType expected;
}

int _unadjustedDelayMs(RetryErrorType type, int attempt) {
  switch (type) {
    case RetryErrorType.transient:
      return min(2000 * (1 << attempt), 120000);
    case RetryErrorType.rateLimit:
      return min(5000 + attempt * 5000, 120000);
    case RetryErrorType.poorQuality:
      const delays = [5000, 15000, 30000, 60000, 120000];
      return delays[min(attempt, delays.length - 1)];
    case RetryErrorType.permanent:
    case RetryErrorType.networkSwitch:
      return 0;
  }
}

int _adjustedDelayMs(RetryErrorType type, int attempt, NetworkQuality quality) {
  if (quality == NetworkQuality.offline) return 30000;
  final base = _unadjustedDelayMs(type, attempt);
  switch (quality) {
    case NetworkQuality.fair:
      return base * 3 ~/ 2;
    case NetworkQuality.poor:
      return base * 2;
    case NetworkQuality.excellent:
    case NetworkQuality.good:
    case NetworkQuality.offline:
      return base;
  }
}

NetworkQuality _expectedQuality(int latencyMs, double packetLoss) {
  if (latencyMs < 50 && packetLoss < 0.01) return NetworkQuality.excellent;
  if (latencyMs < 100 && packetLoss < 0.05) return NetworkQuality.good;
  if (latencyMs < 300 && packetLoss < 0.1) return NetworkQuality.fair;
  return NetworkQuality.poor;
}

NetworkQuality _expectedBandwidthQuality(double mbps) {
  if (mbps > 10.0) return NetworkQuality.excellent;
  if (mbps > 5.0) return NetworkQuality.good;
  if (mbps > 1.0) return NetworkQuality.fair;
  return NetworkQuality.poor;
}

NetworkOperation _op({
  NetworkOperationStatus status = NetworkOperationStatus.queued,
  int retryCount = 0,
  int maxRetries = 5,
  int? progressBytes,
  int? totalBytes,
}) {
  return NetworkOperation(
    id: 'op-1',
    operationType: NetworkOperationType.orderSync,
    entityId: 'entity-1',
    status: status,
    priority: NetworkOperationPriority.normal,
    retryCount: retryCount,
    maxRetries: maxRetries,
    progressBytes: progressBytes,
    totalBytes: totalBytes,
    createdAt: DateTime(2026, 12, 6, 10, 0),
  );
}

void main() {
  group('HTTP status matrix', () {
    const statuses = [
      100, 101, 200, 201, 202, 204, 301, 302, 304, 400, 401, 403, 404, 405,
      409, 410, 413, 422, 425, 429, 431, 500, 501, 502, 503, 504, 505, 507,
      511,
    ];
    for (final status in statuses) {
      test('HTTP $status classifies and retries as expected', () {
        final expected = _expectedHttpStatus(status);
        expect(
          NetworkRetryStrategy.classifyHttpStatus(status),
          expected,
          reason: 'status $status',
        );
        expect(
          NetworkRetryStrategy.isAuthErrorStatus(status),
          status == 401 || status == 403,
          reason: 'status $status auth check',
        );
        expect(
          NetworkRetryStrategy.shouldRetry(
            error: _errorForHttpType(expected),
            attemptCount: 0,
          ),
          expected != RetryErrorType.permanent,
          reason: 'status $status at attempt 0',
        );
        expect(
          NetworkRetryStrategy.shouldRetry(
            error: _errorForHttpType(expected),
            attemptCount: 5,
          ),
          isFalse,
          reason: 'status $status at max retries',
        );
      });
    }
  });

  group('Postgrest exception codes', () {
    const codes = [
      '23505', '42P01', '42703', '42P07', '42804', '401', '403', '429',
      '500', '502', '503', '404',
    ];
    for (final code in codes) {
      for (final attempt in [0, 1, 4, 5]) {
        test('Postgrest $code at attempt $attempt', () {
          final expected = _expectedPostgrestCode(code);
          final error = PostgrestException(message: 'error $code', code: code);
          expect(
            NetworkRetryStrategy.classifyError(error),
            expected,
            reason: 'code $code',
          );
          expect(
            NetworkRetryStrategy.shouldRetry(
              error: error,
              attemptCount: attempt,
            ),
            expected != RetryErrorType.permanent && attempt < 5,
            reason: 'code $code attempt $attempt',
          );
        });
      }
    }
  });

  group('String error classification', () {
    const cases = [
      _StringCase(
        'SocketException',
        'SocketException: Connection failed',
        RetryErrorType.transient,
      ),
      _StringCase(
        'TimeoutException',
        'TimeoutException after 0:00:30',
        RetryErrorType.transient,
      ),
      _StringCase(
        'HandshakeException',
        'HandshakeException: Connection terminated',
        RetryErrorType.transient,
      ),
      _StringCase(
        'Failed host lookup',
        'SocketException: Failed host lookup: example.com',
        RetryErrorType.transient,
      ),
      _StringCase(
        'CERTIFICATE_VERIFY_FAILED',
        'CERTIFICATE_VERIFY_FAILED: self signed certificate',
        RetryErrorType.transient,
      ),
      _StringCase(
        'SSL',
        'SSL error: handshake failed',
        RetryErrorType.transient,
      ),
      _StringCase(
        'connection refused bare phrase',
        'connection refused',
        RetryErrorType.transient,
      ),
      _StringCase(
        'connection reset bare phrase',
        'connection reset by peer',
        RetryErrorType.transient,
      ),
      _StringCase(
        'closed stream',
        'Bad state: Cannot add new events after calling close',
        RetryErrorType.permanent,
      ),
      _StringCase(
        'unknown error',
        'unknown error',
        RetryErrorType.permanent,
      ),
    ];
    for (final c in cases) {
      for (final attempt in [0, 1, 4, 5]) {
        test('${c.label} at attempt $attempt', () {
          final error = c.label == 'closed stream'
              ? StateError(c.text)
              : Exception(c.text);
          expect(
            NetworkRetryStrategy.classifyError(error),
            c.expected,
            reason: c.label,
          );
          expect(
            NetworkRetryStrategy.shouldRetry(
              error: error,
              attemptCount: attempt,
            ),
            c.expected != RetryErrorType.permanent && attempt < 5,
            reason: '${c.label} attempt $attempt',
          );
        });
      }
    }
  });

  group('AuthException and extra Postgrest cases', () {
    test('AuthException 401 is permanent', () {
      const error = AuthException('bad token', statusCode: '401');
      expect(
        NetworkRetryStrategy.classifyError(error),
        RetryErrorType.permanent,
      );
      expect(
        NetworkRetryStrategy.shouldRetry(error: error, attemptCount: 0),
        isFalse,
      );
    });
    test('AuthException 403 is permanent', () {
      const error = AuthException('forbidden', statusCode: '403');
      expect(
        NetworkRetryStrategy.classifyError(error),
        RetryErrorType.permanent,
      );
      expect(
        NetworkRetryStrategy.shouldRetry(error: error, attemptCount: 0),
        isFalse,
      );
    });
    test('AuthException 500 is transient', () {
      const error = AuthException('server error', statusCode: '500');
      expect(
        NetworkRetryStrategy.classifyError(error),
        RetryErrorType.transient,
      );
      expect(
        NetworkRetryStrategy.shouldRetry(error: error, attemptCount: 0),
        isTrue,
      );
      expect(
        NetworkRetryStrategy.shouldRetry(error: error, attemptCount: 5),
        isFalse,
      );
    });
    test('AuthException 429 is transient, auth has no rate limit branch', () {
      const error = AuthException('too many requests', statusCode: '429');
      expect(
        NetworkRetryStrategy.classifyError(error),
        RetryErrorType.transient,
      );
      expect(
        NetworkRetryStrategy.shouldRetry(error: error, attemptCount: 0),
        isTrue,
      );
    });
    test('AuthException 400 is transient', () {
      const error = AuthException('bad request', statusCode: '400');
      expect(
        NetworkRetryStrategy.classifyError(error),
        RetryErrorType.transient,
      );
      expect(
        NetworkRetryStrategy.shouldRetry(error: error, attemptCount: 0),
        isTrue,
      );
    });
    test('AuthException without status is transient', () {
      const error = AuthException('network hiccup');
      expect(
        NetworkRetryStrategy.classifyError(error),
        RetryErrorType.transient,
      );
      expect(
        NetworkRetryStrategy.shouldRetry(error: error, attemptCount: 0),
        isTrue,
      );
    });
    test('Postgrest rate limit by message is rateLimit', () {
      const error = PostgrestException(message: 'rate limit exceeded');
      expect(
        NetworkRetryStrategy.classifyError(error),
        RetryErrorType.rateLimit,
      );
      expect(
        NetworkRetryStrategy.shouldRetry(error: error, attemptCount: 0),
        isTrue,
      );
      expect(
        NetworkRetryStrategy.shouldRetry(error: error, attemptCount: 5),
        isFalse,
      );
    });
    test('Postgrest unknown code falls through to transient', () {
      const error = PostgrestException(message: 'odd', code: '99999');
      expect(
        NetworkRetryStrategy.classifyError(error),
        RetryErrorType.transient,
      );
      expect(
        NetworkRetryStrategy.shouldRetry(error: error, attemptCount: 0),
        isTrue,
      );
    });
  });

  group('Delay matrix', () {
    const attempts = [0, 1, 2, 3, 5, 10];
    const types = [
      RetryErrorType.transient,
      RetryErrorType.rateLimit,
      RetryErrorType.poorQuality,
    ];
    const qualities = [
      NetworkQuality.excellent,
      NetworkQuality.good,
      NetworkQuality.fair,
      NetworkQuality.poor,
      NetworkQuality.offline,
    ];
    for (final attempt in attempts) {
      for (final type in types) {
        for (final quality in qualities) {
          test('delay $type attempt $attempt quality $quality', () {
            final delay = NetworkRetryStrategy.calculateDelay(
              attempt: attempt,
              quality: quality,
              errorType: type,
            );
            final adjusted = _adjustedDelayMs(type, attempt, quality);
            final maxJitter = (adjusted * 0.1).round();
            expect(delay.inMilliseconds, greaterThan(0));
            expect(
              delay.inMilliseconds,
              greaterThanOrEqualTo(adjusted),
              reason: 'delay below adjusted base $adjusted ms',
            );
            expect(
              delay.inMilliseconds,
              lessThanOrEqualTo(adjusted + maxJitter + 1),
              reason: 'delay above base plus 10 percent jitter',
            );
            if (quality == NetworkQuality.offline) {
              expect(
                delay.inMilliseconds,
                greaterThanOrEqualTo(30000),
                reason: 'offline delay is at least 30s',
              );
            }
            if (type == RetryErrorType.rateLimit) {
              expect(
                delay.inMilliseconds,
                greaterThanOrEqualTo(5000),
                reason: 'rate limit delay is at least 5s',
              );
            }
          });
        }
      }
    }
    for (final quality in qualities) {
      test('delay permanent is zero for quality $quality', () {
        expect(
          NetworkRetryStrategy.calculateDelay(
            attempt: 3,
            quality: quality,
            errorType: RetryErrorType.permanent,
          ),
          Duration.zero,
        );
      });
    }
    for (final quality in qualities) {
      test('delay networkSwitch is exactly 2s for quality $quality', () {
        expect(
          NetworkRetryStrategy.calculateDelay(
            attempt: 3,
            quality: quality,
            errorType: RetryErrorType.networkSwitch,
          ),
          const Duration(seconds: 2),
        );
      });
    }
    for (final type in types) {
      for (final quality in [
        NetworkQuality.excellent,
        NetworkQuality.poor,
      ]) {
        test('delay $type grows with attempt for quality $quality', () {
          final maxAttempt = type == RetryErrorType.poorQuality ? 4 : 5;
          var previous = -1;
          for (var attempt = 0; attempt <= maxAttempt; attempt++) {
            final delay = NetworkRetryStrategy.calculateDelay(
              attempt: attempt,
              quality: quality,
              errorType: type,
            );
            expect(
              delay.inMilliseconds,
              greaterThan(previous),
              reason: '$type $quality attempt $attempt did not grow',
            );
            previous = delay.inMilliseconds;
          }
        });
      }
    }
  });

  group('Latency and packet loss quality', () {
    const latencies = [0, 10, 49, 50, 99, 100, 299, 300, 500, 1000, 2000, 5000];
    const losses = [0.0, 0.01, 0.05, 0.1, 0.2, 0.5];
    for (final latency in latencies) {
      for (final loss in losses) {
        test('latency ${latency}ms loss $loss gives expected quality', () {
          final metrics = NetworkQualityMetrics(
            latencyMs: latency,
            packetLoss: loss,
            measuredAt: DateTime(2026, 12, 6, 10, 0),
          );
          expect(metrics.toQuality(), _expectedQuality(latency, loss));
        });
      }
    }
    // One extra latency case above the matrix range.
    test('latency 10000ms loss 0.0 is poor, latency alone can cap quality', () {
      final metrics = NetworkQualityMetrics(
        latencyMs: 10000,
        packetLoss: 0.0,
        measuredAt: DateTime(2026, 12, 6, 10, 0),
      );
      expect(metrics.toQuality(), NetworkQuality.poor);
    });
  });

  group('Bandwidth estimates', () {
    const values = [0.0, 0.5, 1.0, 1.01, 5.0, 5.01, 10.0, 10.01, 50.0, 100.0];
    for (final mbps in values) {
      test('bandwidth $mbps mbps estimates quality and speed flags', () {
        final estimate = BandwidthEstimate(
          mbps: mbps,
          quality: NetworkQuality.good,
          measuredAt: DateTime(2026, 12, 6, 10, 0),
        );
        expect(estimate.estimateQuality(), _expectedBandwidthQuality(mbps));
        expect(estimate.isFast, mbps > 5.0);
        expect(estimate.isSlow, mbps < 1.0);
      });
    }
  });

  group('Network type change significance', () {
    const types = [
      NetworkType.wifi,
      NetworkType.mobile,
      NetworkType.ethernet,
      NetworkType.vpn,
      NetworkType.unknown,
    ];
    for (final from in types) {
      for (final to in types) {
        test('type change $from to $to significance', () {
          final change = NetworkTypeChange(
            from: from,
            to: to,
            timestamp: DateTime(2026, 12, 6, 10, 0),
          );
          final expected =
              (from == NetworkType.wifi && to == NetworkType.mobile) ||
              (from == NetworkType.mobile && to == NetworkType.wifi) ||
              (from != NetworkType.unknown && to == NetworkType.unknown);
          expect(change.isSignificant, expected);
        });
      }
    }
  });

  group('Timeouts, retries, pause and messages per quality', () {
    const expectedRetries = {
      NetworkQuality.excellent: 3,
      NetworkQuality.good: 3,
      NetworkQuality.fair: 5,
      NetworkQuality.poor: 7,
      NetworkQuality.offline: 10,
    };
    const expectedTimeouts = {
      NetworkQuality.excellent: 10,
      NetworkQuality.good: 20,
      NetworkQuality.fair: 30,
      NetworkQuality.poor: 60,
      NetworkQuality.offline: 90,
    };
    for (final quality in NetworkQuality.values) {
      test('quality $quality retries, timeout and pause', () {
        expect(
          NetworkRetryStrategy.recommendMaxRetries(quality),
          expectedRetries[quality],
        );
        expect(
          NetworkRetryStrategy.recommendTimeout(quality),
          Duration(seconds: expectedTimeouts[quality]!),
        );
        expect(
          NetworkRetryStrategy.shouldPauseUntilBetterNetwork(quality),
          quality == NetworkQuality.offline || quality == NetworkQuality.poor,
        );
        expect(quality.displayName, isNotEmpty);
        expect(
          quality.isGoodEnough,
          quality == NetworkQuality.excellent || quality == NetworkQuality.good,
        );
        expect(
          quality.isSlow,
          quality == NetworkQuality.fair || quality == NetworkQuality.poor,
        );
        expect(quality.isOffline, quality == NetworkQuality.offline);
      });
    }
    for (final attempt in [1, 3]) {
      test('transient friendly message attempt $attempt says Retrying', () {
        final message = NetworkRetryStrategy.getUserFriendlyMessage(
          error: Exception('SocketException: down'),
          attemptCount: attempt,
          quality: NetworkQuality.good,
        );
        expect(message, contains('Retrying'));
        expect(message, contains('(Attempt $attempt)'));
      });
    }
    for (final attempt in [0, 2]) {
      test('rate limit friendly message attempt $attempt says busy', () {
        final message = NetworkRetryStrategy.getUserFriendlyMessage(
          error: const PostgrestException(message: 'rate limit', code: '429'),
          attemptCount: attempt,
          quality: NetworkQuality.good,
        );
        expect(message, contains('busy'));
      });
    }
    for (final attempt in [0, 2]) {
      test('permanent friendly message attempt $attempt says Unable to complete', () {
        final message = NetworkRetryStrategy.getUserFriendlyMessage(
          error: const PostgrestException(message: 'schema', code: '42P01'),
          attemptCount: attempt,
          quality: NetworkQuality.good,
        );
        expect(message, contains('Unable to complete'));
      });
    }
    test('networkSwitch and poorQuality messages are unreachable via classifyError', () {
      final errors = [
        Exception('SocketException: down'),
        PostgrestException(message: 'rate limit', code: '429'),
        PostgrestException(message: 'schema', code: '42P01'),
        StateError('Bad state: Cannot add new events after calling close'),
        Exception('unknown error'),
        AuthException('bad token', statusCode: '401'),
        AuthException('network hiccup'),
      ];
      for (final error in errors) {
        expect(
          NetworkRetryStrategy.classifyError(error),
          isNot(RetryErrorType.networkSwitch),
          reason: error.toString(),
        );
        expect(
          NetworkRetryStrategy.classifyError(error),
          isNot(RetryErrorType.poorQuality),
          reason: error.toString(),
        );
        expect(
          NetworkRetryStrategy.getUserFriendlyMessage(
            error: error,
            attemptCount: 1,
            quality: NetworkQuality.poor,
          ),
          isNot(contains('Network changed')),
        );
        expect(
          NetworkRetryStrategy.getUserFriendlyMessage(
            error: error,
            attemptCount: 1,
            quality: NetworkQuality.poor,
          ),
          isNot(contains('Slow network')),
        );
      }
    });
  });

  group('Network operation models', () {
    test('operation type orderSync value round trip', () {
      expect(NetworkOperationType.orderSync.value, 'order_sync');
      expect(
        NetworkOperationType.fromString('order_sync'),
        NetworkOperationType.orderSync,
      );
    });
    test('operation type attachmentUpload value round trip', () {
      expect(NetworkOperationType.attachmentUpload.value, 'attachment_upload');
      expect(
        NetworkOperationType.fromString('attachment_upload'),
        NetworkOperationType.attachmentUpload,
      );
    });
    test('operation type batchSync value round trip', () {
      expect(NetworkOperationType.batchSync.value, 'batch_sync');
      expect(
        NetworkOperationType.fromString('batch_sync'),
        NetworkOperationType.batchSync,
      );
    });
    test('operation type unknown string throws ArgumentError', () {
      expect(
        () => NetworkOperationType.fromString('nope'),
        throwsArgumentError,
      );
    });
    test('status queued value round trip and flags', () {
      expect(NetworkOperationStatus.queued.value, 'queued');
      expect(
        NetworkOperationStatus.fromString('queued'),
        NetworkOperationStatus.queued,
      );
      expect(NetworkOperationStatus.queued.isActive, isFalse);
      expect(NetworkOperationStatus.queued.isPending, isTrue);
      expect(NetworkOperationStatus.queued.isTerminal, isFalse);
    });
    test('status inProgress value round trip and flags', () {
      expect(NetworkOperationStatus.inProgress.value, 'in_progress');
      expect(
        NetworkOperationStatus.fromString('in_progress'),
        NetworkOperationStatus.inProgress,
      );
      expect(NetworkOperationStatus.inProgress.isActive, isTrue);
      expect(NetworkOperationStatus.inProgress.isPending, isFalse);
      expect(NetworkOperationStatus.inProgress.isTerminal, isFalse);
    });
    test('status paused value round trip and flags', () {
      expect(NetworkOperationStatus.paused.value, 'paused');
      expect(
        NetworkOperationStatus.fromString('paused'),
        NetworkOperationStatus.paused,
      );
      expect(NetworkOperationStatus.paused.isActive, isFalse);
      expect(NetworkOperationStatus.paused.isPending, isTrue);
      expect(NetworkOperationStatus.paused.isTerminal, isFalse);
    });
    test('status completed value round trip and flags', () {
      expect(NetworkOperationStatus.completed.value, 'completed');
      expect(
        NetworkOperationStatus.fromString('completed'),
        NetworkOperationStatus.completed,
      );
      expect(NetworkOperationStatus.completed.isActive, isFalse);
      expect(NetworkOperationStatus.completed.isPending, isFalse);
      expect(NetworkOperationStatus.completed.isTerminal, isTrue);
    });
    test('status failed value round trip and flags', () {
      expect(NetworkOperationStatus.failed.value, 'failed');
      expect(
        NetworkOperationStatus.fromString('failed'),
        NetworkOperationStatus.failed,
      );
      expect(NetworkOperationStatus.failed.isActive, isFalse);
      expect(NetworkOperationStatus.failed.isPending, isFalse);
      expect(NetworkOperationStatus.failed.isTerminal, isTrue);
    });
    test('status unknown string throws ArgumentError', () {
      expect(
        () => NetworkOperationStatus.fromString('nope'),
        throwsArgumentError,
      );
    });
    test('priority high has value 1 and fromInt 1', () {
      expect(NetworkOperationPriority.high.value, 1);
      expect(NetworkOperationPriority.fromInt(1), NetworkOperationPriority.high);
    });
    test('priority normal has value 2 and fromInt 2', () {
      expect(NetworkOperationPriority.normal.value, 2);
      expect(
        NetworkOperationPriority.fromInt(2),
        NetworkOperationPriority.normal,
      );
    });
    test('priority low has value 3 and fromInt 3', () {
      expect(NetworkOperationPriority.low.value, 3);
      expect(NetworkOperationPriority.fromInt(3), NetworkOperationPriority.low);
    });
    test('priority fromInt 0 falls back to normal', () {
      expect(
        NetworkOperationPriority.fromInt(0),
        NetworkOperationPriority.normal,
      );
    });
    test('priority fromInt 99 falls back to normal', () {
      expect(
        NetworkOperationPriority.fromInt(99),
        NetworkOperationPriority.normal,
      );
    });
    test('progress 0 of 100 is 0 percent', () {
      expect(_op(progressBytes: 0, totalBytes: 100).progressPercentage, 0.0);
      expect(_op(progressBytes: 0, totalBytes: 100).hasProgress, isTrue);
    });
    test('progress 50 of 100 is 50 percent', () {
      expect(_op(progressBytes: 50, totalBytes: 100).progressPercentage, 50.0);
    });
    test('progress with null bytes is null and hasProgress false', () {
      final op = _op();
      expect(op.progressPercentage, isNull);
      expect(op.hasProgress, isFalse);
    });
    test('progress with total 0 is null', () {
      expect(_op(progressBytes: 10, totalBytes: 0).progressPercentage, isNull);
    });
    test('progress 25 of 100 hasProgress true', () {
      final op = _op(progressBytes: 25, totalBytes: 100);
      expect(op.progressPercentage, 25.0);
      expect(op.hasProgress, isTrue);
    });
    test('canRetry true when under max and not terminal', () {
      expect(_op(retryCount: 0, maxRetries: 5).canRetry, isTrue);
    });
    test('canRetry false when retry count reaches max', () {
      expect(_op(retryCount: 5, maxRetries: 5).canRetry, isFalse);
    });
    test('canRetry false when completed', () {
      expect(
        _op(status: NetworkOperationStatus.completed).canRetry,
        isFalse,
      );
    });
    test('canRetry false when failed', () {
      expect(_op(status: NetworkOperationStatus.failed).canRetry, isFalse);
    });
    test('copyWith changes status and completedAt only', () {
      final completedAt = DateTime(2026, 12, 6, 11, 0);
      final copied = _op().copyWith(
        status: NetworkOperationStatus.completed,
        completedAt: completedAt,
      );
      expect(copied.status, NetworkOperationStatus.completed);
      expect(copied.completedAt, completedAt);
      expect(copied.id, 'op-1');
      expect(copied.retryCount, 0);
    });
    test('copyWith changes retry count and keeps the rest', () {
      final copied = _op().copyWith(retryCount: 3);
      expect(copied.retryCount, 3);
      expect(copied.status, NetworkOperationStatus.queued);
      expect(copied.entityId, 'entity-1');
    });
    test('toJson and fromJson round trip preserves fields', () {
      final original = NetworkOperation(
        id: 'op-9',
        operationType: NetworkOperationType.attachmentUpload,
        entityId: 'entity-9',
        status: NetworkOperationStatus.inProgress,
        priority: NetworkOperationPriority.high,
        retryCount: 2,
        maxRetries: 5,
        progressBytes: 40,
        totalBytes: 80,
        errorMessage: 'none',
        createdAt: DateTime(2026, 12, 6, 10, 0),
        lastAttemptAt: DateTime(2026, 12, 6, 10, 5),
        metadata: {'key': 'value'},
      );
      final restored = NetworkOperation.fromJson(original.toJson());
      expect(restored.id, 'op-9');
      expect(restored.operationType, NetworkOperationType.attachmentUpload);
      expect(restored.status, NetworkOperationStatus.inProgress);
      expect(restored.priority, NetworkOperationPriority.high);
      expect(restored.retryCount, 2);
      expect(restored.progressPercentage, 50.0);
      expect(restored.metadata, {'key': 'value'});
      expect(restored.metadataJson, contains('key'));
    });
    test('fromJson with null optional fields restores nulls', () {
      final restored = NetworkOperation.fromJson(_op().toJson());
      expect(restored.lastAttemptAt, isNull);
      expect(restored.completedAt, isNull);
      expect(restored.metadata, isNull);
      expect(restored.metadataJson, isNull);
      expect(restored.errorMessage, isNull);
    });
    test('parseMetadata null returns null', () {
      expect(NetworkOperation.parseMetadata(null), isNull);
    });
    test('parseMetadata empty string returns null', () {
      expect(NetworkOperation.parseMetadata(''), isNull);
    });
    test('parseMetadata valid json returns the map', () {
      expect(
        NetworkOperation.parseMetadata('{"orderId":"o1","count":2}'),
        {'orderId': 'o1', 'count': 2},
      );
    });
    test('parseMetadata invalid json returns null', () {
      expect(NetworkOperation.parseMetadata('{bad'), isNull);
    });
    test('parseMetadata json list returns null', () {
      expect(NetworkOperation.parseMetadata('[1,2]'), isNull);
    });
    test('statistics all zero has no pending, active or failures', () {
      const stats = NetworkOperationStatistics(
        total: 0, queued: 0, inProgress: 0, paused: 0, completed: 0, failed: 0,
      );
      expect(stats.pending, 0);
      expect(stats.active, 0);
      expect(stats.hasFailures, isFalse);
      expect(stats.hasActiveOperations, isFalse);
      expect(stats.hasPendingOperations, isFalse);
    });
    test('statistics mixed counts pending and active', () {
      const stats = NetworkOperationStatistics(
        total: 10, queued: 2, inProgress: 3, paused: 1, completed: 3, failed: 1,
      );
      expect(stats.pending, 3);
      expect(stats.active, 3);
      expect(stats.hasFailures, isTrue);
      expect(stats.hasActiveOperations, isTrue);
      expect(stats.hasPendingOperations, isTrue);
    });
    test('statistics failures only reports failures without active work', () {
      const stats = NetworkOperationStatistics(
        total: 2, queued: 0, inProgress: 0, paused: 0, completed: 1, failed: 1,
      );
      expect(stats.pending, 0);
      expect(stats.active, 0);
      expect(stats.hasFailures, isTrue);
      expect(stats.hasActiveOperations, isFalse);
      expect(stats.hasPendingOperations, isFalse);
    });
    test('operation age is about one minute for an operation created a minute ago', () {
      final op = NetworkOperation(
        id: 'op-age',
        operationType: NetworkOperationType.orderSync,
        entityId: 'entity-age',
        status: NetworkOperationStatus.queued,
        priority: NetworkOperationPriority.normal,
        retryCount: 0,
        maxRetries: 5,
        createdAt: DateTime.now().subtract(const Duration(minutes: 1)),
      );
      expect(op.age.inSeconds, greaterThanOrEqualTo(59));
      expect(op.age.inSeconds, lessThan(120));
    });
    test('network type display names are not empty', () {
      for (final type in NetworkType.values) {
        expect(type.displayName, isNotEmpty);
      }
    });
  });

  group('Flapping and mid sync sequences', () {
    for (final length in [6, 7, 8, 9, 10, 11, 12]) {
      test('flapping transient sequence length $length retries then stops at max', () {
        final error = Exception('SocketException: down');
        for (var step = 0; step < length; step++) {
          expect(
            NetworkRetryStrategy.shouldRetry(
              error: error,
              attemptCount: step,
            ),
            step < 5,
            reason: 'transient step $step of $length',
          );
        }
      });
      test('flapping permanent sequence length $length never retries', () {
        const error = PostgrestException(message: 'schema', code: '42P01');
        for (var step = 0; step < length; step++) {
          expect(
            NetworkRetryStrategy.shouldRetry(
              error: error,
              attemptCount: step,
            ),
            isFalse,
            reason: 'permanent step $step of $length',
          );
        }
      });
    }
  });
}
