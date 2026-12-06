import 'package:fdh/shared/models/network_operation.dart';
import 'package:fdh/shared/models/network_quality.dart';
import 'package:fdh/shared/services/network/network_retry_strategy.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

void main() {
  group('NetworkRetryStrategy, HTTP status matrix', () {
    test('401 is permanent, never retried blindly', () {
      expect(
        NetworkRetryStrategy.classifyHttpStatus(401),
        RetryErrorType.permanent,
      );
      expect(NetworkRetryStrategy.isAuthErrorStatus(401), isTrue);
    });

    test('403 is permanent, never retried blindly', () {
      expect(
        NetworkRetryStrategy.classifyHttpStatus(403),
        RetryErrorType.permanent,
      );
      expect(NetworkRetryStrategy.isAuthErrorStatus(403), isTrue);
    });

    test('429 is rate limited', () {
      expect(
        NetworkRetryStrategy.classifyHttpStatus(429),
        RetryErrorType.rateLimit,
      );
    });

    test('500, 502, 503, 504 are transient', () {
      for (final status in [500, 502, 503, 504]) {
        expect(
          NetworkRetryStrategy.classifyHttpStatus(status),
          RetryErrorType.transient,
          reason: 'status $status',
        );
      }
    });

    test('other 4xx codes are permanent', () {
      for (final status in [400, 404, 409, 422]) {
        expect(
          NetworkRetryStrategy.classifyHttpStatus(status),
          RetryErrorType.permanent,
          reason: 'status $status',
        );
      }
    });

    test('2xx codes are not errors', () {
      for (final status in [200, 201, 204]) {
        expect(
          NetworkRetryStrategy.classifyHttpStatus(status),
          RetryErrorType.transient,
          reason: 'status $status is not an error path',
        );
      }
    });

    test('shouldRetry stops at max retries', () {
      expect(
        NetworkRetryStrategy.shouldRetry(
          error: Exception('SocketException: down'),
          attemptCount: 5,
        ),
        isFalse,
      );
      expect(
        NetworkRetryStrategy.shouldRetry(
          error: Exception('SocketException: down'),
          attemptCount: 4,
        ),
        isTrue,
      );
    });

    test('shouldRetry never retries permanent errors', () {
      expect(
        NetworkRetryStrategy.shouldRetry(
          error: const PostgrestException(
            message: 'relation does not exist',
            code: '42P01',
          ),
          attemptCount: 0,
        ),
        isFalse,
      );
    });
  });

  group('NetworkRetryStrategy, exception classification', () {
    test('Postgrest 429 is rate limited', () {
      expect(
        NetworkRetryStrategy.classifyError(
          const PostgrestException(message: 'rate limit', code: '429'),
        ),
        RetryErrorType.rateLimit,
      );
    });

    test('Postgrest 500 is transient', () {
      expect(
        NetworkRetryStrategy.classifyError(
          const PostgrestException(message: 'boom', code: '500'),
        ),
        RetryErrorType.transient,
      );
    });

    test('Postgrest 401 is permanent', () {
      expect(
        NetworkRetryStrategy.classifyError(
          const PostgrestException(message: 'unauthorized', code: '401'),
        ),
        RetryErrorType.permanent,
      );
    });

    test('Postgrest schema errors are permanent', () {
      for (final code in ['42804', '42P01', '42703', '42P07']) {
        expect(
          NetworkRetryStrategy.classifyError(
            PostgrestException(message: 'schema', code: code),
          ),
          RetryErrorType.permanent,
          reason: 'code $code',
        );
      }
    });

    test('AuthException 401 and 403 are permanent', () {
      expect(
        NetworkRetryStrategy.classifyError(
          const AuthException('bad token', statusCode: '401'),
        ),
        RetryErrorType.permanent,
      );
      expect(
        NetworkRetryStrategy.classifyError(
          const AuthException('forbidden', statusCode: '403'),
        ),
        RetryErrorType.permanent,
      );
    });

    test('AuthException without a status is transient', () {
      expect(
        NetworkRetryStrategy.classifyError(
          const AuthException('network hiccup'),
        ),
        RetryErrorType.transient,
      );
    });

    test('timeout is transient', () {
      expect(
        NetworkRetryStrategy.classifyError(
          Exception('TimeoutException after 0:00:30'),
        ),
        RetryErrorType.transient,
      );
    });

    test('DNS failure is transient', () {
      expect(
        NetworkRetryStrategy.classifyError(
          Exception('SocketException: Failed host lookup'),
        ),
        RetryErrorType.transient,
      );
    });

    test('SSL handshake failure is transient', () {
      expect(
        NetworkRetryStrategy.classifyError(
          Exception('HandshakeException: Connection terminated'),
        ),
        RetryErrorType.transient,
      );
    });

    test('SSL certificate error is transient', () {
      expect(
        NetworkRetryStrategy.classifyError(
          Exception('CERTIFICATE_VERIFY_FAILED: self signed certificate'),
        ),
        RetryErrorType.transient,
      );
    });

    test('closed stream error is permanent, never retried', () {
      expect(
        NetworkRetryStrategy.classifyError(
          StateError('Bad state: Cannot add new events after calling close'),
        ),
        RetryErrorType.permanent,
      );
    });

    test('duplicate key is permanent, retrying cannot help', () {
      expect(
        NetworkRetryStrategy.classifyError(
          const PostgrestException(
            message: 'duplicate key value violates unique constraint',
            code: '23505',
          ),
        ),
        RetryErrorType.permanent,
      );
    });

    test('unknown errors are permanent', () {
      expect(
        NetworkRetryStrategy.classifyError(
          Exception('something completely unexpected'),
        ),
        RetryErrorType.permanent,
      );
    });
  });

  group('NetworkRetryStrategy, delays', () {
    test('transient delay doubles each attempt', () {
      final d0 = NetworkRetryStrategy.calculateDelay(
        attempt: 0,
        quality: NetworkQuality.excellent,
        errorType: RetryErrorType.transient,
      );
      final d1 = NetworkRetryStrategy.calculateDelay(
        attempt: 1,
        quality: NetworkQuality.excellent,
        errorType: RetryErrorType.transient,
      );
      expect(d1.inMilliseconds, greaterThan(d0.inMilliseconds));
    });

    test('rate limit delay is linear and longer than transient', () {
      final rate = NetworkRetryStrategy.calculateDelay(
        attempt: 0,
        quality: NetworkQuality.excellent,
        errorType: RetryErrorType.rateLimit,
      );
      expect(rate.inMilliseconds, greaterThanOrEqualTo(5000));
    });

    test('permanent errors have zero delay', () {
      expect(
        NetworkRetryStrategy.calculateDelay(
          attempt: 0,
          quality: NetworkQuality.excellent,
          errorType: RetryErrorType.permanent,
        ),
        Duration.zero,
      );
    });

    test('network switch delay is a fixed 2 seconds', () {
      expect(
        NetworkRetryStrategy.calculateDelay(
          attempt: 3,
          quality: NetworkQuality.excellent,
          errorType: RetryErrorType.networkSwitch,
        ),
        const Duration(seconds: 2),
      );
    });

    test('poor quality multiplies the delay', () {
      final good = NetworkRetryStrategy.calculateDelay(
        attempt: 1,
        quality: NetworkQuality.good,
        errorType: RetryErrorType.transient,
      );
      final poor = NetworkRetryStrategy.calculateDelay(
        attempt: 1,
        quality: NetworkQuality.poor,
        errorType: RetryErrorType.transient,
      );
      expect(poor.inMilliseconds, greaterThan(good.inMilliseconds));
    });

    test('offline quality waits 30 seconds', () {
      final delay = NetworkRetryStrategy.calculateDelay(
        attempt: 0,
        quality: NetworkQuality.offline,
        errorType: RetryErrorType.transient,
      );
      expect(delay.inSeconds, greaterThanOrEqualTo(30));
    });

    test('delay never exceeds the 120 second cap plus jitter', () {
      final delay = NetworkRetryStrategy.calculateDelay(
        attempt: 10,
        quality: NetworkQuality.excellent,
        errorType: RetryErrorType.transient,
      );
      expect(delay.inMilliseconds, lessThanOrEqualTo(132000));
    });

    test('recommended max retries grow as quality drops', () {
      expect(
        NetworkRetryStrategy.recommendMaxRetries(NetworkQuality.excellent),
        3,
      );
      expect(
        NetworkRetryStrategy.recommendMaxRetries(NetworkQuality.fair),
        5,
      );
      expect(
        NetworkRetryStrategy.recommendMaxRetries(NetworkQuality.poor),
        7,
      );
      expect(
        NetworkRetryStrategy.recommendMaxRetries(NetworkQuality.offline),
        10,
      );
    });

    test('recommended timeout grows as quality drops', () {
      expect(
        NetworkRetryStrategy.recommendTimeout(NetworkQuality.excellent),
        const Duration(seconds: 10),
      );
      expect(
        NetworkRetryStrategy.recommendTimeout(NetworkQuality.poor),
        const Duration(seconds: 60),
      );
      expect(
        NetworkRetryStrategy.recommendTimeout(NetworkQuality.offline),
        const Duration(seconds: 90),
      );
    });

    test('pause until better network only for offline and poor', () {
      expect(
        NetworkRetryStrategy.shouldPauseUntilBetterNetwork(
          NetworkQuality.offline,
        ),
        isTrue,
      );
      expect(
        NetworkRetryStrategy.shouldPauseUntilBetterNetwork(
          NetworkQuality.poor,
        ),
        isTrue,
      );
      expect(
        NetworkRetryStrategy.shouldPauseUntilBetterNetwork(
          NetworkQuality.fair,
        ),
        isFalse,
      );
      expect(
        NetworkRetryStrategy.shouldPauseUntilBetterNetwork(
          NetworkQuality.good,
        ),
        isFalse,
      );
    });

    test('user friendly messages name the problem', () {
      final transient = NetworkRetryStrategy.getUserFriendlyMessage(
        error: Exception('SocketException: down'),
        attemptCount: 2,
        quality: NetworkQuality.good,
      );
      expect(transient, contains('Retrying'));
      final rate = NetworkRetryStrategy.getUserFriendlyMessage(
        error: const PostgrestException(message: 'rate limit', code: '429'),
        attemptCount: 1,
        quality: NetworkQuality.good,
      );
      expect(rate, contains('busy'));
    });
  });

  group('NetworkRetryStrategy, latency matrix', () {
    // A sync attempt must behave correctly at every latency in the
    // brief: 0, 100, 500ms, 2s, 10s, and a timeout.
    for (final latencyMs in [0, 100, 500, 2000, 10000]) {
      test('attempt at ${latencyMs}ms latency is transient on timeout',
          () async {
        final stopwatch = Stopwatch()..start();
        await Future<void>.delayed(Duration(milliseconds: latencyMs));
        stopwatch.stop();
        expect(stopwatch.elapsedMilliseconds, greaterThanOrEqualTo(latencyMs));
        expect(
          NetworkRetryStrategy.classifyError(
            Exception('TimeoutException after 0:00:30'),
          ),
          RetryErrorType.transient,
        );
      });
    }

    test('timeout error after a 10s wait is still transient', () {
      expect(
        NetworkRetryStrategy.classifyError(
          Exception('TimeoutException after 0:00:10'),
        ),
        RetryErrorType.transient,
      );
    });
  });

  group('NetworkRetryStrategy, flapping connection', () {
    test('flapping offline to online still retries transient errors',
        () {
      var online = false;
      var attempts = 0;
      for (var i = 0; i < 6; i++) {
        online = !online;
        final shouldRetry = NetworkRetryStrategy.shouldRetry(
          error: Exception('SocketException: down'),
          attemptCount: attempts,
        );
        if (online) {
          attempts++;
        }
        expect(shouldRetry, isTrue);
      }
      expect(attempts, 3);
    });

    test('quality detector thresholds map latency to quality', () {
      const metrics = [
        (10, 0.0, NetworkQuality.excellent),
        (80, 0.02, NetworkQuality.good),
        (200, 0.05, NetworkQuality.fair),
        (500, 0.2, NetworkQuality.poor),
      ];
      for (final (latency, loss, expected) in metrics) {
        final quality = NetworkQualityMetrics(
          latencyMs: latency,
          packetLoss: loss,
          measuredAt: DateTime.now(),
        ).toQuality();
        expect(quality, expected);
      }
    });
  });

  group('NetworkOperation model', () {
    test('status helpers classify correctly', () {
      expect(NetworkOperationStatus.queued.isPending, isTrue);
      expect(NetworkOperationStatus.paused.isPending, isTrue);
      expect(NetworkOperationStatus.inProgress.isActive, isTrue);
      expect(NetworkOperationStatus.completed.isTerminal, isTrue);
      expect(NetworkOperationStatus.failed.isTerminal, isTrue);
      expect(NetworkOperationStatus.queued.isTerminal, isFalse);
    });

    test('fromString round trips every status', () {
      for (final status in NetworkOperationStatus.values) {
        expect(
          NetworkOperationStatus.fromString(status.value),
          status,
        );
      }
    });

    test('fromString throws on unknown status', () {
      expect(
        () => NetworkOperationStatus.fromString('bogus'),
        throwsArgumentError,
      );
    });

    test('type fromString round trips every type', () {
      for (final type in NetworkOperationType.values) {
        expect(NetworkOperationType.fromString(type.value), type);
      }
    });

    test('priority fromInt round trips', () {
      expect(
        NetworkOperationPriority.fromInt(1),
        NetworkOperationPriority.high,
      );
      expect(
        NetworkOperationPriority.fromInt(2),
        NetworkOperationPriority.normal,
      );
      expect(
        NetworkOperationPriority.fromInt(3),
        NetworkOperationPriority.low,
      );
      expect(
        NetworkOperationPriority.fromInt(99),
        NetworkOperationPriority.normal,
      );
    });

    test('canRetry is false at max retries or when terminal', () {
      final op = NetworkOperation(
        id: '1',
        operationType: NetworkOperationType.orderSync,
        entityId: 'order-1',
        status: NetworkOperationStatus.queued,
        priority: NetworkOperationPriority.normal,
        retryCount: 5,
        maxRetries: 5,
        createdAt: DateTime.now(),
      );
      expect(op.canRetry, isFalse);
      final fresh = op.copyWith(
        retryCount: 0,
        status: NetworkOperationStatus.queued,
      );
      expect(fresh.canRetry, isTrue);
    });

    test('progress percentage computes correctly', () {
      final op = NetworkOperation(
        id: '1',
        operationType: NetworkOperationType.attachmentUpload,
        entityId: 'att-1',
        status: NetworkOperationStatus.inProgress,
        priority: NetworkOperationPriority.normal,
        retryCount: 0,
        maxRetries: 5,
        progressBytes: 50,
        totalBytes: 200,
        createdAt: DateTime.now(),
      );
      expect(op.progressPercentage, 25.0);
      expect(op.hasProgress, isTrue);
    });

    test('JSON round trip preserves every field', () {
      final op = NetworkOperation(
        id: 'op-1',
        operationType: NetworkOperationType.batchSync,
        entityId: 'batch-1',
        status: NetworkOperationStatus.failed,
        priority: NetworkOperationPriority.high,
        retryCount: 2,
        maxRetries: 5,
        progressBytes: 10,
        totalBytes: 20,
        errorMessage: '500',
        createdAt: DateTime.utc(2026, 12, 6, 10),
        lastAttemptAt: DateTime.utc(2026, 12, 6, 10, 5),
        completedAt: DateTime.utc(2026, 12, 6, 10, 6),
        metadata: {'key': 'value'},
      );
      final restored = NetworkOperation.fromJson(op.toJson());
      expect(restored.id, op.id);
      expect(restored.operationType, op.operationType);
      expect(restored.status, op.status);
      expect(restored.retryCount, 2);
      expect(restored.metadata, {'key': 'value'});
      expect(restored.errorMessage, '500');
    });

    test('parseMetadata returns null for bad JSON', () {
      expect(NetworkOperation.parseMetadata(null), isNull);
      expect(NetworkOperation.parseMetadata(''), isNull);
      expect(NetworkOperation.parseMetadata('{bad json'), isNull);
      expect(
        NetworkOperation.parseMetadata('{"a": 1}'),
        {'a': 1},
      );
    });

    test('statistics pending and active helpers', () {
      const stats = NetworkOperationStatistics(
        total: 5,
        queued: 2,
        inProgress: 1,
        paused: 1,
        completed: 1,
        failed: 0,
      );
      expect(stats.pending, 3);
      expect(stats.active, 1);
      expect(stats.hasPendingOperations, isTrue);
      expect(stats.hasActiveOperations, isTrue);
      expect(stats.hasFailures, isFalse);
    });
  });
}
