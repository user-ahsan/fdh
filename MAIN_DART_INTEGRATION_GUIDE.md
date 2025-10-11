# Main.dart Integration Guide

## Quick Integration Steps

Add the following code to your `lib/main.dart` file after Supabase initialization.

---

## 1. Import Required Services

Add these imports at the top of `main.dart`:

```dart
import 'shared/services/core/connectivity_service.dart';
import 'features/sync/data/background_sync_service.dart';
import 'shared/services/realtime/realtime_sync_service.dart';
import 'features/orders/data/db/app_database.dart';
```

---

## 2. Update Initialization Code

Find your Supabase initialization block and add the following **after** it:

```dart
// Existing Supabase initialization
await Supabase.initialize(
  url: 'YOUR_SUPABASE_URL',
  anonKey: 'YOUR_ANON_KEY',
);

// ========== ADD THIS BLOCK ==========

// Initialize connectivity service
try {
  await ConnectivityService.initialize();
  print('✅ Connectivity service initialized');
} catch (e) {
  print('❌ Connectivity service initialization failed: $e');
}

// Initialize background sync (WorkManager for mobile)
try {
  await BackgroundSyncService.initialize();
  print('✅ Background sync service initialized');
} catch (e) {
  print('❌ Background sync initialization failed: $e');
}

// Initialize realtime sync if authenticated
final session = Supabase.instance.client.auth.currentSession;
if (session != null) {
  try {
    final realtimeService = RealtimeSyncService(
      AppDatabase.instance.ordersDao,
      Supabase.instance.client,
    );
    await realtimeService.initialize();
    print('✅ Realtime sync service initialized');
  } catch (e) {
    print('❌ Realtime sync initialization failed: $e');
  }
} else {
  print('⚠️ Skipping realtime sync (no active session)');
}

// ========== END OF NEW BLOCK ==========
```

---

## 3. Complete Example

Here's a complete example of the initialization flow:

```dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  // Initialize Supabase
  await Supabase.initialize(
    url: 'YOUR_SUPABASE_URL',
    anonKey: 'YOUR_ANON_KEY',
  );
  
  // Initialize database
  await AppDatabase.ensureInitialized();
  
  // Initialize connectivity service
  try {
    await ConnectivityService.initialize();
    print('✅ Connectivity service initialized');
  } catch (e) {
    print('❌ Connectivity service initialization failed: $e');
  }
  
  // Initialize background sync
  try {
    await BackgroundSyncService.initialize();
    print('✅ Background sync service initialized');
  } catch (e) {
    print('❌ Background sync initialization failed: $e');
  }
  
  // Initialize realtime sync if authenticated
  final session = Supabase.instance.client.auth.currentSession;
  if (session != null) {
    try {
      final realtimeService = RealtimeSyncService(
        AppDatabase.instance.ordersDao,
        Supabase.instance.client,
      );
      await realtimeService.initialize();
      print('✅ Realtime sync service initialized');
    } catch (e) {
      print('❌ Realtime sync initialization failed: $e');
    }
  } else {
    print('⚠️ Skipping realtime sync (no active session)');
  }
  
  runApp(
    ProviderScope(
      child: MyApp(),
    ),
  );
}
```

---

## 4. Authentication Flow Integration

If you want to enable realtime sync **after** user login, add this to your login success handler:

```dart
// In your login/signup success handler
Future<void> onAuthSuccess() async {
  try {
    // Get the realtime service from provider
    final realtimeService = ref.read(realtimeSyncServiceProvider);
    await realtimeService.initialize();
    print('✅ Realtime sync enabled after login');
  } catch (e) {
    print('❌ Failed to enable realtime sync: $e');
  }
}
```

And in your logout handler:

```dart
// In your logout handler
Future<void> onLogout() async {
  try {
    // Get the realtime service from provider
    final realtimeService = ref.read(realtimeSyncServiceProvider);
    await realtimeService.dispose();
    print('✅ Realtime sync disabled after logout');
  } catch (e) {
    print('❌ Failed to disable realtime sync: $e');
  }
  
  // Continue with normal logout
  await authService.signOut();
}
```

---

## 5. Verify Integration

After integration, check your console logs for:

```
✅ Connectivity service initialized
✅ Background sync service initialized
✅ Realtime sync service initialized
```

If you see errors, check:

1. **Import paths** are correct
2. **Supabase SQL script** has been executed
3. **Internet connection** is available
4. **User is authenticated** (for realtime sync)

---

## 6. Testing Realtime Sync

### Test 1: Two Devices
1. Sign in on Device A and Device B with the same account
2. Create an order on Device A
3. Check Device B - order should appear instantly

### Test 2: Offline → Online
1. Turn off network on Device A
2. Create an order on Device A
3. Turn on network
4. Order should sync to server
5. Check Device B - order should appear

### Test 3: Update Order
1. Edit an order on Device A (change customer name)
2. Check Device B - change should appear instantly
3. Edit the same order on Device B
4. Check Device A - change should appear instantly

---

## 7. Optional: Add Realtime Status Indicator

Display realtime connection status in your UI:

```dart
// In your widget
Widget build(BuildContext context) {
  final realtimeService = ref.watch(realtimeSyncServiceProvider);
  
  return StreamBuilder<RealtimeStatus>(
    stream: realtimeService.statusStream,
    builder: (context, snapshot) {
      final isConnected = snapshot.data?.isConnected ?? false;
      
      return Row(
        children: [
          Icon(
            isConnected ? Icons.cloud_done : Icons.cloud_off,
            color: isConnected ? Colors.green : Colors.grey,
          ),
          Text(isConnected ? 'Live' : 'Offline'),
        ],
      );
    },
  );
}
```

---

## 8. Troubleshooting

### Issue: "Realtime subscription error"
**Solution**: Execute the `supabase_realtime_setup.sql` script

### Issue: "No session found"
**Solution**: This is normal if user is not logged in. Realtime will initialize after login.

### Issue: "WorkManager initialization failed"
**Solution**: This is expected on desktop platforms (Windows/macOS/Linux). WorkManager only works on mobile.

### Issue: Orders not syncing in real-time
**Solution**: 
1. Check Supabase SQL script was executed
2. Verify RLS policies allow SELECT
3. Check console for subscription status
4. Ensure both devices are online
5. Verify user is authenticated

---

## 9. Performance Notes

- **Realtime subscriptions** use minimal bandwidth (only deltas)
- **Background sync** runs every 15 minutes on mobile
- **Adaptive sync** reduces data usage on poor networks
- **Session refresh** happens automatically before expiry

---

## 10. Security Notes

- Realtime subscriptions are **user-scoped** (owner filter)
- Session tokens are **automatically refreshed**
- RLS policies **prevent unauthorized access**
- Local database is **isolated per user**

---

## ✅ Integration Complete!

Once you've added this code and executed the SQL script, your app will have:

- ✅ Real-time synchronization across devices
- ✅ Automatic background sync
- ✅ Network quality adaptation
- ✅ Session management
- ✅ Offline-first architecture

**Need help? Check the `OFFLINE_ONLINE_SYNC_IMPLEMENTATION.md` for full details.**

