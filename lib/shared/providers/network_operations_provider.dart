import 'package:hooks_riverpod/hooks_riverpod.dart';
import '../../features/orders/data/db/app_database.dart';
import '../models/network_operation.dart';
import '../models/network_quality.dart';
import '../services/network/network_operation_queue_service.dart';
import '../services/network/network_operation_processor.dart';
import '../services/network/network_quality_detector.dart';

final networkQueueServiceProvider = Provider<NetworkOperationQueueService>((
  ref,
) {
  final dao = AppDatabase.instance.ordersDao;
  return NetworkOperationQueueService(dao);
});

final networkProcessorProvider = Provider<NetworkOperationProcessor>((ref) {
  final queueService = ref.watch(networkQueueServiceProvider);
  final dao = AppDatabase.instance.ordersDao;
  final processor = NetworkOperationProcessor(queueService, dao);

  ref.onDispose(() {
    processor.stop();
  });

  return processor;
});

final networkOperationsStatisticsProvider =
    StreamProvider<NetworkOperationStatistics>((ref) async* {
      final queueService = ref.watch(networkQueueServiceProvider);

      yield await queueService.getStatistics();

      await for (final _ in NetworkOperationQueueService.operationUpdates) {
        yield await queueService.getStatistics();
      }
    });

final pendingOperationsProvider = StreamProvider<List<NetworkOperation>>((
  ref,
) async* {
  final queueService = ref.watch(networkQueueServiceProvider);

  yield await queueService.getPendingOperations();

  await for (final _ in NetworkOperationQueueService.operationUpdates) {
    yield await queueService.getPendingOperations();
  }
});

final activeOperationsProvider = StreamProvider<List<NetworkOperation>>((
  ref,
) async* {
  final queueService = ref.watch(networkQueueServiceProvider);

  yield await queueService.getActiveOperations();

  await for (final _ in NetworkOperationQueueService.operationUpdates) {
    yield await queueService.getActiveOperations();
  }
});

final failedOperationsProvider = StreamProvider<List<NetworkOperation>>((
  ref,
) async* {
  final queueService = ref.watch(networkQueueServiceProvider);

  yield await queueService.getFailedOperations();

  await for (final _ in NetworkOperationQueueService.operationUpdates) {
    yield await queueService.getFailedOperations();
  }
});

final networkQualityProvider = StreamProvider<NetworkQuality>((ref) async* {
  yield await NetworkQualityDetector.detect();

  await for (final quality in NetworkQualityDetector.monitorQuality(
    interval: const Duration(minutes: 2),
  )) {
    yield quality;
  }
});

final retryFailedOperationsProvider = Provider((ref) {
  return () async {
    final queueService = ref.read(networkQueueServiceProvider);
    await queueService.retryFailed();
  };
});

final clearFailedOperationsProvider = Provider((ref) {
  return () async {
    final queueService = ref.read(networkQueueServiceProvider);
    await queueService.clearFailed();
  };
});

final clearCompletedOperationsProvider = Provider((ref) {
  return () async {
    final queueService = ref.read(networkQueueServiceProvider);
    await queueService.clearCompleted();
  };
});

final pauseAllOperationsProvider = Provider((ref) {
  return () async {
    final queueService = ref.read(networkQueueServiceProvider);
    await queueService.pauseAllActive();
  };
});

final resumeAllOperationsProvider = Provider((ref) {
  return () async {
    final queueService = ref.read(networkQueueServiceProvider);
    await queueService.resumePausedOperations();
  };
});
