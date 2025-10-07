<!-- 7511f544-e71a-4185-b721-fb9fa985cc58 8ff1dd36-1a0f-4f91-9b92-e7cdeefa325a -->
# Order Reminder Notification System

## Overview

Implement comprehensive order reminder system with local notifications, database schema migration, and inline time customization UI across all order screens.

## Implementation Steps

### 1. Dependencies & Platform Configuration

**Add to `pubspec.yaml`:**

- `flutter_local_notifications: ^17.2.3`
- `timezone: ^0.9.4` (for scheduled notifications)

**Android Configuration (`android/app/src/main/AndroidManifest.xml`):**

- Add notification permissions
- Add foreground service permission (Android 13+)
- Configure notification channels

**iOS Configuration (`ios/Runner/Info.plist`):**

- Add notification permission strings

### 2. Database Schema Migration (v4 → v5)

**Update `lib/features/orders/data/db/drift_tables.dart`:**

- Add `reminderEnabled` (BoolColumn, default false)
- Add `reminderDaysBeforeDelivery` (IntColumn, default 1)
- Add `reminderTime` (TextColumn, nullable, format "HH:mm")
- Add `notificationId` (IntColumn, nullable)

**Update `lib/features/orders/data/db/app_database.dart`:**

- Increment `schemaVersion` to 5
- Add migration logic in `onUpgrade` for schema version 5
- Add self-heal migration check for reminder columns

### 3. Update Data Models

**Update `lib/shared/models/order.dart`:**

- Add reminder fields to Order class
- Update `copyWith`, `toJson`, `fromJson` methods
- Set default values (reminderEnabled: false, reminderDaysBeforeDelivery: 1, reminderTime: "12:00")

**Update `lib/features/orders/data/db/orders_dao.dart`:**

- Add reminder fields handling in CRUD operations
- Add method to get upcoming reminders

### 4. Notification Service

**Create `lib/shared/services/notifications/reminder_notification_service.dart`:**

- Initialize flutter_local_notifications
- Configure Android notification channels
- Configure iOS notification settings
- Methods:
- `scheduleOrderReminder(Order order)` - schedule notification
- `cancelOrderReminder(String orderId, int? notificationId)` - cancel notification
- `rescheduleOrderReminder(Order order)` - update notification
- `handleNotificationTap()` - navigate to order details

**Create `lib/shared/services/notifications/timezone_helper.dart`:**

- Initialize timezone database
- Convert local time to TZDateTime
- Helper methods for date/time calculations

### 5. Reminder UI Widget

**Create `lib/shared/widgets/order_reminder_widget.dart`:**

- Card-based layout matching existing UI style
- Components:
- Toggle switch for enable/disable reminder
- Days before delivery selector (pills: 1, 2, 3, 7, 14 days)
- Time picker section with:
  - Hour slider (0-23)
  - Minute slider (0-59, step 15)
  - Display formatted time
  - Reset button (pill-shaped) to reset to default (1 day, 12:00 PM)
- Dropdown icon to collapse/expand time customization
- State management with hooks
- Callbacks for value changes

### 6. Integration into Screens

**Update `lib/features/orders/presentation/screens/orders/create_order_screen.dart`:**

- Add reminder state variables (enabled, days, time)
- Add OrderReminderWidget after DeliveryDateSelector
- Pass reminder values when creating/updating order
- Schedule notification after successful save

**Update `lib/features/orders/presentation/screens/orders/order_detail_screen.dart`:**

- Add OrderReminderWidget in appropriate section
- Load existing reminder settings from order
- Update notification when reminder settings change
- Match card layout with other info sections

### 7. Notification Lifecycle Management

**Update `lib/main.dart`:**

- Initialize timezone database
- Initialize notification service
- Request notification permissions (iOS)
- Set up notification tap handler

**Update OrdersDao methods:**

- Auto-schedule reminder when order created/updated if enabled
- Auto-cancel reminder when order deleted or marked completed
- Sync notification ID with database

### 8. Providers Setup

**Create `lib/shared/services/notifications/notification_providers.dart`:**

- Provider for ReminderNotificationService singleton
- Stream provider for pending notifications

## Key Features

- **Default Values:** 1 day before delivery, 12:00 PM
- **Inline Time Picker:** Hour and minute sliders, no dialogs
- **Reset Button:** Pill-shaped button to restore defaults
- **Platform Support:** Both Android and iOS with proper permissions
- **Database Migration:** Safe migration from schema v4 to v5
- **Lifecycle Management:** Auto-schedule/cancel based on order state
- **UI Consistency:** Matches existing gradient, card, and section styles

## Files to Create

- `lib/shared/services/notifications/reminder_notification_service.dart`
- `lib/shared/services/notifications/timezone_helper.dart`
- `lib/shared/services/notifications/notification_providers.dart`
- `lib/shared/widgets/order_reminder_widget.dart`

## Files to Modify

- `pubspec.yaml`
- `android/app/src/main/AndroidManifest.xml`
- `ios/Runner/Info.plist`
- `lib/features/orders/data/db/drift_tables.dart`
- `lib/features/orders/data/db/app_database.dart`
- `lib/shared/models/order.dart`
- `lib/features/orders/data/db/orders_dao.dart`
- `lib/features/orders/presentation/screens/orders/create_order_screen.dart`
- `lib/features/orders/presentation/screens/orders/order_detail_screen.dart`
- `lib/main.dart`
- `lib/shared/providers/providers.dart`

### To-dos

- [ ] Add flutter_local_notifications and timezone dependencies, configure Android/iOS permissions
- [ ] Add reminder fields to Orders table with Drift migration v4→v5
- [ ] Update Order model and OrdersDao with reminder fields
- [ ] Create ReminderNotificationService and timezone helpers
- [ ] Create OrderReminderWidget with sliders and reset button
- [ ] Integrate reminder widget into create/edit and detail screens
- [ ] Initialize notifications in main.dart and set up providers
- [ ] Implement auto-schedule/cancel logic in DAO operations