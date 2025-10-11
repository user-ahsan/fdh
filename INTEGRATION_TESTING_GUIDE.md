# Integration Testing Guide

## Overview

This guide provides comprehensive test scenarios to validate the offline-first architecture implementation. Execute these tests to ensure all features are working correctly.

---

## Prerequisites

Before testing:

1. ✅ Execute `supabase_realtime_setup.sql` in Supabase SQL Editor
2. ✅ Update `lib/main.dart` with initialization code (see `MAIN_DART_INTEGRATION_GUIDE.md`)
3. ✅ Have at least 2 test devices/emulators (for real-time testing)
4. ✅ Have a test Supabase account with valid credentials

---

## Test Environment Setup

### Test Account
- Email: `test@example.com`
- Password: `TestPassword123!`

### Test Devices
- **Device A**: Primary device (e.g., Physical phone)
- **Device B**: Secondary device (e.g., Emulator)

---

## Test Scenarios

### Test 1: Basic Offline → Online Sync ✅

**Objective**: Verify orders created offline sync when online

**Steps**:
1. Open app on Device A
2. Sign in
3. Turn OFF Wi-Fi/mobile data
4. Create a new order:
   - Customer: "John Doe"
   - Phone: "1234567890"
   - Delivery Date: Tomorrow
   - Add 2 garments
5. Verify order appears in list with "pending" sync status
6. Turn ON Wi-Fi/mobile data
7. Wait 5 seconds

**Expected Results**:
- ✅ Order syncs automatically
- ✅ Sync status changes to "synced"
- ✅ No error messages
- ✅ Order has remoteId

**Pass/Fail**: _______

---

### Test 2: Session Refresh After Offline Period ✅

**Objective**: Verify session refreshes after extended offline period

**Steps**:
1. Sign in on Device A
2. Note session expiry time (check logs)
3. Turn OFF network
4. Wait until <30 minutes before session expiry
5. Turn ON network
6. Create and sync an order

**Expected Results**:
- ✅ Session refreshes automatically
- ✅ Order syncs successfully
- ✅ No re-authentication required
- ✅ Logs show "Session refreshed successfully"

**Pass/Fail**: _______

---

### Test 3: Real-time Sync Between Devices ✅

**Objective**: Verify real-time updates across devices

**Steps**:
1. Sign in with same account on Device A and Device B
2. On Device A, create a new order:
   - Customer: "Jane Smith"
   - Phone: "9876543210"
3. Observe Device B

**Expected Results**:
- ✅ Order appears on Device B within 2 seconds
- ✅ All order details match
- ✅ Status indicator shows "Live" or connected

**Pass/Fail**: _______

---

### Test 4: Real-time Order Update ✅

**Objective**: Verify updates propagate in real-time

**Steps**:
1. Sign in on Device A and Device B
2. On Device A, open an existing order
3. Change customer name to "Updated Customer"
4. Save changes
5. Observe Device B

**Expected Results**:
- ✅ Customer name updates on Device B within 2 seconds
- ✅ Updated timestamp reflects change
- ✅ No conflicts or data loss

**Pass/Fail**: _______

---

### Test 5: Network Quality Adaptation ✅

**Objective**: Verify adaptive sync on poor network

**Steps**:
1. Use network throttling tool (Chrome DevTools or similar)
2. Set network to "Slow 3G" or "2G"
3. Create 3 orders with large attachments (>5MB each)
4. Trigger manual sync
5. Monitor sync behavior

**Expected Results**:
- ✅ Sync timeout increases to 20-30 seconds
- ✅ Large attachments skipped or deferred
- ✅ Critical orders (today's) sync first
- ✅ Max 5 orders synced on poor network

**Pass/Fail**: _______

---

### Test 6: Sync Coordinator Prevents Overlapping Syncs ✅

**Objective**: Verify sync coordination prevents duplicates

**Steps**:
1. Create 10 pending orders offline
2. Go online
3. Quickly trigger manual sync 3 times in a row (tap sync button rapidly)
4. Monitor logs for sync operations

**Expected Results**:
- ✅ Only 1 sync operation executes
- ✅ Subsequent syncs wait or skip (within 5s interval)
- ✅ Logs show "Sync already in progress"
- ✅ All 10 orders eventually sync

**Pass/Fail**: _______

---

### Test 7: Error Recovery - Network Failure ✅

**Objective**: Verify automatic retry on network failure

**Steps**:
1. Create order offline
2. Go online for 2 seconds
3. Turn OFF network mid-sync
4. Wait 5 seconds
5. Turn ON network

**Expected Results**:
- ✅ Sync fails gracefully
- ✅ Order status shows "failed"
- ✅ Automatic retry after 5 seconds
- ✅ Eventually syncs successfully

**Pass/Fail**: _______

---

### Test 8: Priority-Based Sync ✅

**Objective**: Verify critical orders sync first

**Steps**:
1. Create 3 orders offline:
   - Order A: Delivery date = 30 days from now (LOW priority)
   - Order B: Delivery date = Tomorrow (HIGH priority)
   - Order C: Delivery date = Today (CRITICAL priority)
2. Go online
3. Monitor sync order

**Expected Results**:
- ✅ Order C syncs first (Critical)
- ✅ Order B syncs second (High)
- ✅ Order A syncs last (Low)
- ✅ All orders eventually sync

**Pass/Fail**: _______

---

### Test 9: Database Integrity Check ✅

**Objective**: Verify database integrity service works

**Steps**:
1. Navigate to settings/debug screen (if available) or run programmatically
2. Trigger database integrity check
3. Review results

**Expected Results**:
- ✅ Check completes without errors
- ✅ No orphaned garments detected
- ✅ No orphaned attachments detected
- ✅ All sync statuses valid

**Pass/Fail**: _______

---

### Test 10: Offline Queue UI ✅

**Objective**: Verify visual sync queue management

**Steps**:
1. Create 5 orders offline
2. Navigate to Sync Queue screen
3. Go online
4. Observe queue updates
5. Manually retry a failed order (if any)

**Expected Results**:
- ✅ All 5 orders visible in queue
- ✅ Status icons show correctly (pending/syncing/synced)
- ✅ Queue updates in real-time as orders sync
- ✅ Manual retry works
- ✅ "Sync All" button works

**Pass/Fail**: _______

---

### Test 11: Network Cost Management ✅

**Objective**: Verify data plan awareness

**Steps**:
1. Go to settings
2. Set data plan mode to "WiFi Only"
3. Disconnect WiFi, connect to mobile data
4. Try to sync
5. Reconnect WiFi
6. Try to sync again

**Expected Results**:
- ✅ Sync blocked on mobile data
- ✅ User notified about WiFi requirement
- ✅ Sync proceeds on WiFi
- ✅ Data usage tracked

**Pass/Fail**: _______

---

### Test 12: WorkManager Background Sync (Mobile Only) ✅

**Objective**: Verify periodic background sync

**Steps**:
1. Create order offline
2. Go online
3. Close app completely
4. Wait 15 minutes
5. Reopen app

**Expected Results**:
- ✅ Order synced while app was closed (mobile only)
- ✅ Desktop: Sync happens on app reopen
- ✅ WorkManager respects battery/network constraints

**Pass/Fail**: _______

---

### Test 13: Conflict Resolution ✅

**Objective**: Verify Last-Write-Wins conflict resolution

**Steps**:
1. Create order on Device A
2. Wait for sync
3. Go offline on both devices
4. Edit customer name on Device A: "Customer A"
5. Edit customer name on Device B: "Customer B"
6. Device A goes online first (wait for sync)
7. Device B goes online

**Expected Results**:
- ✅ Last update (Device B) wins
- ✅ Final customer name: "Customer B"
- ✅ No error or data corruption
- ✅ Both devices show same data after sync

**Pass/Fail**: _______

---

### Test 14: Session Expiry During Offline ✅

**Objective**: Verify session expiry handling

**Steps**:
1. Sign in
2. Go offline
3. Wait >1 hour (or manipulate device time)
4. Create order offline
5. Go online

**Expected Results**:
- ✅ Session refresh attempted
- ✅ If refresh fails, user prompted to re-authenticate
- ✅ After re-auth, pending orders sync
- ✅ No data loss

**Pass/Fail**: _______

---

### Test 15: Attachment Sync on Poor Network ✅

**Objective**: Verify attachment handling on poor network

**Steps**:
1. Throttle network to "Slow 3G"
2. Create order with 3 large attachments (>2MB each)
3. Trigger sync
4. Monitor attachment upload behavior

**Expected Results**:
- ✅ Order metadata syncs first
- ✅ Large attachments deferred or uploaded slowly
- ✅ No timeout errors
- ✅ Attachments eventually sync

**Pass/Fail**: _______

---

## Automated Test Checklist

### Session Management
- [ ] Session validates before sync
- [ ] Session refreshes <30min before expiry
- [ ] Expired sessions trigger re-auth
- [ ] Session logs are detailed

### Sync Coordination
- [ ] Overlapping syncs prevented
- [ ] 5-second debouncing works
- [ ] Sync stats tracked correctly
- [ ] Force flag bypasses debouncing

### Network Awareness
- [ ] Network quality detected correctly
- [ ] Timeouts adapt to quality
- [ ] Poor network limits orders synced
- [ ] Offline skips sync

### Real-time Sync
- [ ] INSERT events handled
- [ ] UPDATE events handled
- [ ] DELETE events handled
- [ ] Reconnection works
- [ ] User filtering works

### Database Integrity
- [ ] Orphaned records detected
- [ ] Invalid statuses detected
- [ ] Repair functionality works
- [ ] VACUUM completes

### Error Recovery
- [ ] Errors categorized correctly
- [ ] Network errors retry with backoff
- [ ] Auth errors trigger refresh
- [ ] Database errors logged

### Priority Sync
- [ ] Critical orders sync first
- [ ] Delivery date prioritization works
- [ ] Max orders limit respected
- [ ] Statistics accurate

### Network Cost
- [ ] WiFi-only mode works
- [ ] Metered mode limits data
- [ ] Usage tracking accurate
- [ ] Strategy recommendations correct

### UI
- [ ] Queue screen shows all pending
- [ ] Status icons update correctly
- [ ] Manual retry works
- [ ] Sync all works

### Background Sync
- [ ] WorkManager initialized (mobile)
- [ ] 15-minute periodic sync works
- [ ] Battery constraints respected
- [ ] Network constraints respected

---

## Performance Benchmarks

### Sync Performance
- **Single order sync**: < 2 seconds
- **10 orders sync**: < 10 seconds
- **Order with 5 attachments**: < 15 seconds

### Real-time Latency
- **INSERT propagation**: < 2 seconds
- **UPDATE propagation**: < 2 seconds
- **DELETE propagation**: < 2 seconds

### Network Quality Impact
- **Excellent (>10 Mbps)**: 5s timeout
- **Good (5-10 Mbps)**: 10s timeout
- **Fair (1-5 Mbps)**: 10s timeout
- **Poor (<1 Mbps)**: 20-30s timeout

---

## Debugging Tips

### Enable Detailed Logging

Add to your app initialization:

```dart
// Enable verbose logging
DetailedLogger.setLogLevel(LogLevel.verbose);
```

### Check Realtime Connection

```dart
final realtimeService = ref.read(realtimeSyncServiceProvider);
print('Realtime connected: ${realtimeService.isConnected}');
```

### Monitor Sync Coordinator

```dart
final coordinator = SyncCoordinator();
print('Sync stats: ${coordinator.getSyncStats()}');
```

### Check Database Integrity

```dart
final integrityService = ref.read(databaseIntegrityServiceProvider);
final result = await integrityService.checkIntegrity();
print('Database healthy: ${result.isHealthy}');
print('Issues: ${result.issues}');
```

---

## Common Issues and Solutions

### Issue: Real-time not working
**Solution**:
1. Verify `supabase_realtime_setup.sql` executed
2. Check RLS policies allow SELECT
3. Verify user is authenticated
4. Check console for subscription status

### Issue: Orders not syncing
**Solution**:
1. Check internet connection
2. Verify session is valid
3. Check sync coordinator for blocks
4. Review error logs

### Issue: WorkManager not running
**Solution**:
1. This is expected on desktop platforms
2. On mobile, check battery/network constraints
3. Verify WorkManager initialized successfully

### Issue: Session expires frequently
**Solution**:
1. Check Supabase project settings
2. Verify session refresh is working
3. Review session expiry time (should be >1 hour)

---

## Test Report Template

```
=================================
INTEGRATION TEST REPORT
=================================

Date: _______________
Tester: _______________
App Version: _______________
Platform: _______________

Test Results:
- Test 1: _____ (Pass/Fail)
- Test 2: _____ (Pass/Fail)
- Test 3: _____ (Pass/Fail)
- Test 4: _____ (Pass/Fail)
- Test 5: _____ (Pass/Fail)
- Test 6: _____ (Pass/Fail)
- Test 7: _____ (Pass/Fail)
- Test 8: _____ (Pass/Fail)
- Test 9: _____ (Pass/Fail)
- Test 10: _____ (Pass/Fail)
- Test 11: _____ (Pass/Fail)
- Test 12: _____ (Pass/Fail)
- Test 13: _____ (Pass/Fail)
- Test 14: _____ (Pass/Fail)
- Test 15: _____ (Pass/Fail)

Total Passed: ___ / 15
Total Failed: ___ / 15

Issues Found:
1. _______________
2. _______________
3. _______________

Overall Status: _____ (Pass/Fail)

Notes:
_______________
_______________
_______________
```

---

## Next Steps After Testing

1. **Document Issues**: Create tickets for any failures
2. **Performance Tuning**: Adjust timeouts/limits based on results
3. **User Feedback**: Beta test with real users
4. **Monitor Metrics**: Track sync success rate, latency
5. **Iterate**: Fix issues and re-test

---

## Success Criteria

To pass integration testing:

- ✅ **15/15 test scenarios pass**
- ✅ **No data loss** in any scenario
- ✅ **Sync success rate** > 95%
- ✅ **Real-time latency** < 3 seconds
- ✅ **No crashes** or critical errors

---

*Good luck with testing! Report any issues to the development team.*

