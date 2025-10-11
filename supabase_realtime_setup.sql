-- =====================================================
-- Supabase Realtime Configuration for Orders Table
-- =====================================================
-- Execute this script in your Supabase SQL Editor
-- to enable real-time synchronization for the orders table
-- =====================================================

-- Step 1: Enable Realtime for Orders Table
-- This allows the client to subscribe to real-time changes
ALTER PUBLICATION supabase_realtime ADD TABLE orders;

-- Step 2: Create Performance Indexes
-- These indexes optimize realtime queries and filtering

-- Index for filtering by owner and sorting by update time
CREATE INDEX IF NOT EXISTS idx_orders_owner_updated 
  ON orders(owner, updated_at DESC);

-- Index for local_id lookups (for matching local to remote orders)
CREATE INDEX IF NOT EXISTS idx_orders_local_id 
  ON orders(local_id) WHERE local_id IS NOT NULL;

-- Index for sync status queries
CREATE INDEX IF NOT EXISTS idx_orders_sync_status 
  ON orders(sync_status, updated_at DESC);

-- Step 3: Verify Realtime is Enabled
-- This query should return at least one row with tablename = 'orders'
SELECT 
  schemaname,
  tablename,
  pubname
FROM pg_publication_tables 
WHERE pubname = 'supabase_realtime'
  AND tablename = 'orders';

-- Step 4: Verify RLS Policies Exist
-- This query shows all policies on the orders table
SELECT 
  schemaname,
  tablename,
  policyname,
  permissive,
  roles,
  cmd,
  qual
FROM pg_policies 
WHERE tablename = 'orders';

-- Step 5: Create SELECT Policy (if not exists)
-- Realtime requires SELECT permission for subscriptions
DO $$ 
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies 
    WHERE tablename = 'orders' 
      AND policyname = 'Users can view own orders'
      AND cmd = 'SELECT'
  ) THEN
    CREATE POLICY "Users can view own orders"
      ON orders FOR SELECT
      USING (auth.uid() = owner);
  END IF;
END $$;

-- Step 6: Verify Index Creation
-- This query confirms all indexes were created successfully
SELECT 
  schemaname,
  tablename,
  indexname,
  indexdef
FROM pg_indexes
WHERE tablename = 'orders'
  AND indexname LIKE 'idx_orders_%';

-- =====================================================
-- Success! Realtime is now configured for orders table
-- =====================================================
-- Next steps:
-- 1. Verify queries above return expected results
-- 2. Update your Flutter app's main.dart
-- 3. Test real-time sync between devices
-- =====================================================

