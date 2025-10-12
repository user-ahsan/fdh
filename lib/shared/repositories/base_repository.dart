/// Base repository interface defining common CRUD operations
///
/// This provides a consistent API for data access across the application.
/// Implementing repositories should handle data persistence and retrieval logic.
///
/// Type Parameters:
/// - T: The entity type (e.g., Order, Customer)
/// - ID: The identifier type (e.g., String, int)
abstract class BaseRepository<T, ID> {
  /// Retrieve an entity by its unique identifier
  /// Returns null if the entity is not found
  Future<T?> getById(ID id);

  /// Retrieve all entities, optionally filtered
  ///
  /// [filters] is a map of filter criteria specific to the entity type
  /// Examples:
  /// - {'status': 'active'}
  /// - {'startDate': DateTime, 'endDate': DateTime}
  /// - {'limit': 20, 'offset': 0} for pagination
  Future<List<T>> getAll({Map<String, dynamic>? filters});

  /// Create a new entity
  /// Returns the created entity (may include generated IDs)
  Future<T> create(T entity);

  /// Update an existing entity
  /// Returns the updated entity
  Future<T> update(ID id, T entity);

  /// Delete an entity by its unique identifier
  Future<void> delete(ID id);

  /// Watch entities for real-time updates
  ///
  /// Returns a stream that emits whenever entities change
  /// [filters] can be used to watch specific subsets
  Stream<List<T>> watch({Map<String, dynamic>? filters});
}
