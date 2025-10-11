import 'package:drift/drift.dart';

// Orders table
class Orders extends Table {
  TextColumn get id => text()();
  TextColumn get orderNumber => text()();
  TextColumn get customerName => text()();
  TextColumn get phone => text()();
  TextColumn get address => text().nullable()();
  DateTimeColumn get orderReceivedAt => dateTime()();
  DateTimeColumn get deliveryDate => dateTime()();
  TextColumn get status => text().withDefault(const Constant('active'))();
  TextColumn get notes => text().nullable()();
  TextColumn get measurements => text().nullable()();
  RealColumn get total => real().withDefault(const Constant(0))();
  RealColumn get paid => real().withDefault(const Constant(0))();
  RealColumn get remaining => real().withDefault(const Constant(0))();
  TextColumn get syncStatus => text().withDefault(const Constant('pending'))();
  TextColumn get remoteId => text().nullable()();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  BoolColumn get reminderEnabled =>
      boolean().withDefault(const Constant(false))();
  IntColumn get reminderDaysBeforeDelivery =>
      integer().withDefault(const Constant(1))();
  TextColumn get reminderTime => text().withDefault(const Constant('12:00'))();
  IntColumn get notificationId => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

// Garments table
class Garments extends Table {
  TextColumn get id => text()();
  TextColumn get orderId => text().references(Orders, #id)();
  TextColumn get type => text()();
  TextColumn get garmentType => text().nullable()(); // Full GarmentType as JSON
  TextColumn get measurements =>
      text().nullable()(); // Garment measurements as JSON
  IntColumn get quantity => integer().withDefault(const Constant(1))();
  RealColumn get rate => real().withDefault(const Constant(0))();
  TextColumn get notes => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// Attachments table
class Attachments extends Table {
  TextColumn get id => text()();
  TextColumn get orderId => text().references(Orders, #id)();
  TextColumn get fileName => text()();
  TextColumn get filePath => text()();
  TextColumn get thumbnailPath => text().nullable()();
  TextColumn get mimeType => text()();
  IntColumn get fileSize => integer()();
  IntColumn get thumbnailSize => integer().nullable()();
  BoolColumn get uploaded => boolean().withDefault(const Constant(false))();
  BoolColumn get thumbnailUploaded =>
      boolean().withDefault(const Constant(false))();
  TextColumn get remoteUrl => text().nullable()();
  TextColumn get thumbnailRemoteUrl => text().nullable()();
  TextColumn get syncStatus => text().withDefault(const Constant('pending'))();
  TextColumn get errorMessage => text().nullable()();
  IntColumn get retryCount => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// Sync logs table
class SyncLogs extends Table {
  TextColumn get id => text()();
  TextColumn get orderId => text().references(Orders, #id)();
  TextColumn get status => text()();
  TextColumn get errorMessage => text().nullable()();
  IntColumn get attemptCount => integer().withDefault(const Constant(0))();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get lastAttemptAt => dateTime().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

// Header templates table
@DataClassName('HeaderTemplateEntity')
class HeaderTemplates extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  BoolColumn get isDefault => boolean().withDefault(const Constant(false))();
  RealColumn get heightMm => real()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();
  TextColumn get syncStatus => text().withDefault(const Constant('pending'))();
  TextColumn get remoteId => text().nullable()();
  BoolColumn get deleted => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {id};
}

// Header cells table
@DataClassName('HeaderCellEntity')
class HeaderCells extends Table {
  TextColumn get id => text()();
  TextColumn get templateId =>
      text().references(HeaderTemplates, #id, onDelete: KeyAction.cascade)();
  TextColumn get type => text()();
  RealColumn get x => real()();
  RealColumn get y => real()();
  RealColumn get width => real()();
  RealColumn get height => real()();
  TextColumn get content => text().nullable()();
  TextColumn get businessFieldKey => text().nullable()();
  TextColumn get textAlign => text().withDefault(const Constant('left'))();
  RealColumn get fontSize => real().withDefault(const Constant(14.0))();
  BoolColumn get bold => boolean().withDefault(const Constant(false))();
  BoolColumn get italic => boolean().withDefault(const Constant(false))();
  TextColumn get backgroundColor => text().nullable()();
  TextColumn get textColor => text().nullable()();
  TextColumn get borderColor => text().nullable()();
  RealColumn get borderWidth => real().withDefault(const Constant(0.0))();
  BoolColumn get borderTop => boolean().withDefault(const Constant(false))();
  BoolColumn get borderRight => boolean().withDefault(const Constant(false))();
  BoolColumn get borderBottom => boolean().withDefault(const Constant(false))();
  BoolColumn get borderLeft => boolean().withDefault(const Constant(false))();
  RealColumn get paddingTop => real().withDefault(const Constant(2.0))();
  RealColumn get paddingRight => real().withDefault(const Constant(4.0))();
  RealColumn get paddingBottom => real().withDefault(const Constant(2.0))();
  RealColumn get paddingLeft => real().withDefault(const Constant(4.0))();
  RealColumn get opacity => real().withDefault(const Constant(1.0))();
  IntColumn get zIndex => integer().withDefault(const Constant(0))();
  TextColumn get visibilityCondition => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get updatedAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// Network operations queue table
class NetworkOperationsQueue extends Table {
  TextColumn get id => text()();
  TextColumn get operationType => text()();
  TextColumn get entityId => text()();
  TextColumn get status => text().withDefault(const Constant('queued'))();
  IntColumn get priority => integer().withDefault(const Constant(2))();
  IntColumn get retryCount => integer().withDefault(const Constant(0))();
  IntColumn get maxRetries => integer().withDefault(const Constant(5))();
  IntColumn get progressBytes => integer().nullable()();
  IntColumn get totalBytes => integer().nullable()();
  TextColumn get errorMessage => text().nullable()();
  DateTimeColumn get createdAt => dateTime()();
  DateTimeColumn get lastAttemptAt => dateTime().nullable()();
  DateTimeColumn get completedAt => dateTime().nullable()();
  TextColumn get metadata => text().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

// Notification logs table
class NotificationLogs extends Table {
  TextColumn get id => text()();
  TextColumn get orderId => text().references(Orders, #id)();
  IntColumn get notificationId => integer()();
  TextColumn get title => text()();
  TextColumn get body => text()();
  DateTimeColumn get scheduledAt => dateTime()();
  DateTimeColumn get deliveredAt => dateTime().nullable()();
  BoolColumn get wasDelivered => boolean().withDefault(const Constant(false))();
  BoolColumn get wasTapped => boolean().withDefault(const Constant(false))();
  DateTimeColumn get tappedAt => dateTime().nullable()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}

// Audit logs table for tracking all operations
class AuditLogs extends Table {
  TextColumn get id => text()();
  TextColumn get operationType =>
      text()(); // 'create', 'update', 'delete', 'sync'
  TextColumn get entityType =>
      text()(); // 'order', 'garment', 'attachment', etc.
  TextColumn get entityId => text()();
  TextColumn get userId =>
      text().nullable()(); // User who performed the operation
  TextColumn get oldValues => text().nullable()(); // JSON of previous values
  TextColumn get newValues => text().nullable()(); // JSON of new values
  TextColumn get metadata => text().nullable()(); // Additional context
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column> get primaryKey => {id};
}
