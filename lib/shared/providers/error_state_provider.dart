import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../models/app_error.dart';

/// State representing error information and retry status
class ErrorState {
  final AppError? error;
  final bool isRetrying;
  final int retryCount;
  final DateTime? lastRetryAt;
  final int maxRetries;

  const ErrorState({
    this.error,
    this.isRetrying = false,
    this.retryCount = 0,
    this.lastRetryAt,
    this.maxRetries = 3,
  });

  /// Check if retry limit has been reached
  bool get hasExceededRetryLimit => retryCount >= maxRetries;

  /// Check if error exists
  bool get hasError => error != null;

  /// Check if can retry
  bool get canRetry {
    return hasError &&
        !isRetrying &&
        !hasExceededRetryLimit &&
        (error?.shouldRetry ?? false);
  }

  /// Get time since last retry
  Duration? get timeSinceLastRetry {
    if (lastRetryAt == null) return null;
    return DateTime.now().difference(lastRetryAt!);
  }

  /// Copy with new values
  ErrorState copyWith({
    AppError? error,
    bool? isRetrying,
    int? retryCount,
    DateTime? lastRetryAt,
    int? maxRetries,
    bool clearError = false,
  }) {
    return ErrorState(
      error: clearError ? null : (error ?? this.error),
      isRetrying: isRetrying ?? this.isRetrying,
      retryCount: retryCount ?? this.retryCount,
      lastRetryAt: lastRetryAt ?? this.lastRetryAt,
      maxRetries: maxRetries ?? this.maxRetries,
    );
  }

  @override
  String toString() {
    return 'ErrorState(error: $error, isRetrying: $isRetrying, retryCount: $retryCount)';
  }
}

/// Notifier for managing error state
class ErrorNotifier extends StateNotifier<ErrorState> {
  ErrorNotifier(Ref ref) : super(const ErrorState());

  /// Set an error
  void setError(AppError error) {
    print('[ErrorNotifier] Setting error: ${error.code} - ${error.message}');
    state = ErrorState(error: error);
  }

  /// Clear the current error
  void clearError() {
    print('[ErrorNotifier] Clearing error');
    state = const ErrorState();
  }

  /// Retry the failed operation
  ///
  /// [retryAction] is the function to execute for retry
  Future<bool> retry(Future<void> Function() retryAction) async {
    if (!state.canRetry) {
      print(
        '[ErrorNotifier] Cannot retry: ${state.hasExceededRetryLimit ? "retry limit exceeded" : "not retryable"}',
      );
      return false;
    }

    print(
      '[ErrorNotifier] Attempting retry ${state.retryCount + 1}/${state.maxRetries}',
    );

    state = state.copyWith(
      isRetrying: true,
      retryCount: state.retryCount + 1,
      lastRetryAt: DateTime.now(),
    );

    try {
      // Execute the retry action
      await retryAction();

      // Success - clear error
      print('[ErrorNotifier] Retry successful');
      state = const ErrorState();
      return true;
    } catch (e, stackTrace) {
      // Retry failed
      print('[ErrorNotifier] Retry failed: $e');

      final newError = AppError.fromException(
        e,
        stackTrace: stackTrace,
        context: 'ErrorNotifier.retry',
      );

      state = state.copyWith(error: newError, isRetrying: false);

      return false;
    }
  }

  /// Reset retry count (useful when error changes)
  void resetRetryCount() {
    state = state.copyWith(retryCount: 0);
  }

  /// Set custom max retries
  void setMaxRetries(int maxRetries) {
    state = state.copyWith(maxRetries: maxRetries);
  }
}

/// Global error state provider
final errorStateProvider = StateNotifierProvider<ErrorNotifier, ErrorState>((
  ref,
) {
  return ErrorNotifier(ref);
});

/// Provider for checking if there's an active error
final hasErrorProvider = Provider<bool>((ref) {
  return ref.watch(errorStateProvider).hasError;
});

/// Provider for checking if retry is in progress
final isRetryingProvider = Provider<bool>((ref) {
  return ref.watch(errorStateProvider).isRetrying;
});

/// Provider for checking if can retry
final canRetryProvider = Provider<bool>((ref) {
  return ref.watch(errorStateProvider).canRetry;
});

/// Provider for getting current error message
final currentErrorMessageProvider = Provider<String?>((ref) {
  return ref.watch(errorStateProvider).error?.userMessage;
});
