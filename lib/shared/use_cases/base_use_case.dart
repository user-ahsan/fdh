/// Base use case interface for business logic operations
///
/// Use cases encapsulate specific business operations and orchestrate
/// the interaction between repositories, services, and other components.
///
/// Type Parameters:
/// - TInput: The input data type for the use case
/// - TOutput: The output/result type from the use case
abstract class BaseUseCase<TInput, TOutput> {
  /// Execute the use case with the given input
  ///
  /// This method contains the business logic for the operation.
  /// It should handle validation, orchestration, and error handling.
  Future<TOutput> execute(TInput input);
}

/// Use case with no input parameter
abstract class NoInputUseCase<TOutput> {
  Future<TOutput> execute();
}

/// Use case with no output (void operations)
abstract class VoidUseCase<TInput> {
  Future<void> execute(TInput input);
}
