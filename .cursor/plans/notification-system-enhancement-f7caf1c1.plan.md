<!-- f7caf1c1-63d2-4605-ab88-d6dc2a0f6f01 16e65560-493c-4126-99d2-6efcbedd2188 -->
# Notification System Enhancement

## Overview

Implement notification history storage, optimize notification content with detailed order information, and add a notifications screen with an icon in the app bar alongside the cloud sync icon.

## Database Schema Changes

### Add NotificationLogs Table

**File: `lib/features/orders/data/db/drift_tables.dart`**

Add new table after `NetworkOperationsQueue`:

```dart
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
```

**File: `lib/features/orders/data/db/app_database.dart`**

- Add `NotificationLogs` to tables list in `@DriftDatabase`
- Increment `schemaVersion` from 10 to 11
- Add migration logic in `onUpgrade` for v11

### Create DAO for Notification Logs

**File: `lib/features/orders/data/db/notification_logs_dao.dart`** (new)

```dart
@DriftAccessor(tables: [NotificationLogs, Orders])
class NotificationLogsDao extends DatabaseAccessor<AppDatabase> with _$NotificationLogsDaoMixin {
  Future<void> insertLog(NotificationLogsCompanion log);
  Future<void> markAsDelivered(String id);
  Future<void> markAsTapped(String id);
  Stream<List<NotificationLogWithOrder>> watchAllLogs();
  Future<List<NotificationLogWithOrder>> getAllLogs();
  Future<void> deleteLogsForOrder(String orderId);
}
```

## Enhanced Notification Content

**File: `lib/shared/services/notifications/reminder_notification_service.dart`**

Update `scheduleOrderReminder` method (lines 77-113):

- Change notification body to include:
  - Order number
  - Customer name  
  - Garment types with quantities (e.g., "2x Sherwani, 1x Waistcoat")
  - Delivery date
- Example: "Order #ORD-001 for Ali Khan: 2x Sherwani, 1x Waistcoat - Due on 12/25/2024"

Add method to log notifications:

```dart
Future<void> _logNotification({
  required String orderId,
  required int notificationId,
  required String title,
  required String body,
  required DateTime scheduledAt,
});
```

Update `_onNotificationTap` callback (line 68-73):

- Mark notification as tapped in database
- Navigate to order detail screen using orderId payload

## Notifications Screen

**File: `lib/features/orders/presentation/screens/notifications/notifications_screen.dart`** (new)

Create screen to display notification history:

- AppBar with title "Notifications"
- List of notifications sorted by scheduled date (most recent first)
- Each item shows:
  - Notification icon (bell)
  - Title and body text
  - Scheduled/delivered time
  - Status badge (pending/delivered/tapped)
- Tap notification to navigate to order detail
- Empty state when no notifications
- Pull to refresh to reload

### Notification Item Widget

**File: `lib/features/orders/presentation/widgets/notification_item_widget.dart`** (new)

Display individual notification with:

- Icon based on status
- Title (bold)
- Body text (2 lines max with ellipsis)
- Formatted time ago (e.g., "2 hours ago", "Yesterday")
- Visual indicator for unread/pending

## App Bar Integration

**File: `lib/features/orders/presentation/screens/orders/tabbed_home_screen.dart`**

Update AppBar actions (line 127-145):

```dart
actions: [
  const NetworkOperationsStatusWidget(),
  IconButton(
    icon: Stack(
      children: [
        const Icon(Icons.notifications_outlined),
        // Badge for pending count
        StreamBuilder<int>(
          stream: ref.watch(pendingNotificationsCountProvider.stream),
          builder: (context, snapshot) {
            final count = snapshot.data ?? 0;
            if (count == 0) return SizedBox.shrink();
            return Positioned(
              right: 0,
              top: 0,
              child: Container(
                padding: EdgeInsets.all(2),
                decoration: BoxDecoration(
                  color: Colors.red,
                  shape: BoxShape.circle,
                ),
                constraints: BoxConstraints(minWidth: 16, minHeight: 16),
                child: Text(
                  count > 99 ? '99+' : count.toString(),
                  style: TextStyle(color: Colors.white, fontSize: 10),
                  textAlign: TextAlign.center,
                ),
              ),
            );
          },
        ),
      ],
    ),
    onPressed: () {
      Navigator.push(
        context,
        MaterialPageRoute(builder: (_) => const NotificationsScreen()),
      );
    },
    tooltip: 'Notifications',
  ),
],
```

## Providers

**File: `lib/shared/services/notifications/notification_providers.dart`**

Add providers:

```dart
final notificationLogsDaoProvider = Provider<NotificationLogsDao>((ref) {
  return ref.watch(databaseProvider).notificationLogsDao;
});

final notificationsStreamProvider = StreamProvider<List<NotificationLogWithOrder>>((ref) {
  return ref.watch(notificationLogsDaoProvider).watchAllLogs();
});

final pendingNotificationsCountProvider = StreamProvider<int>((ref) {
  return ref.watch(notificationsStreamProvider.stream).map((logs) {
    return logs.where((log) => !log.wasDelivered).length;
  });
});
```

## Model Classes

**File: `lib/shared/models/notification_log.dart`** (new)

```dart
class NotificationLogWithOrder {
  final NotificationLog log;
  final Order? order;
  
  const NotificationLogWithOrder({required this.log, this.order});
}
```

## Integration Points

1. **When scheduling notification**: Call `_logNotification` to store in database
2. **When notification delivered**: System callback marks as delivered
3. **When notification tapped**: Mark as tapped, navigate to order
4. **When order deleted**: Clean up associated notification logs
5. **App bar badge**: Shows count of pending (undelivered) notifications

## Key Files to Modify

1. `lib/features/orders/data/db/drift_tables.dart` - Add NotificationLogs table
2. `lib/features/orders/data/db/app_database.dart` - Schema version & migration
3. `lib/features/orders/data/db/notification_logs_dao.dart` - New DAO
4. `lib/shared/services/notifications/reminder_notification_service.dart` - Enhanced content & logging
5. `lib/features/orders/presentation/screens/notifications/notifications_screen.dart` - New screen
6. `lib/features/orders/presentation/widgets/notification_item_widget.dart` - New widget
7. `lib/features/orders/presentation/screens/orders/tabbed_home_screen.dart` - App bar icon
8. `lib/shared/services/notifications/notification_providers.dart` - New providers
9. `lib/shared/models/notification_log.dart` - New model

### To-dos

- [ ] Add NotificationLogs table to drift_tables.dart and update database schema to v11
- [ ] Create NotificationLogsDao with CRUD operations and stream queries
- [ ] Update notification body to include order number, customer name, garments with quantities, and delivery date
- [ ] Implement notification logging when scheduling and track delivery/tap status
- [ ] Create NotificationLogWithOrder model class
- [ ] Add providers for notification logs stream and pending count
- [ ] Build NotificationsScreen with list of notification history
- [ ] Create NotificationItemWidget to display individual notifications
- [ ] Add notifications icon to app bar in tabbed_home_screen.dart with badge showing pending count