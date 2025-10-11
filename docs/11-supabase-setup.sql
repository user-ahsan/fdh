-- =====================================================
-- Supabase Database Schema for DulhaHouse Order Management
-- =====================================================
-- Execute this script in your Supabase SQL Editor
-- to set up the complete database schema for the application
-- =====================================================

-- Step 1: Create user_settings table for business settings sync
CREATE TABLE IF NOT EXISTS public.user_settings (
  id UUID DEFAULT gen_random_uuid() PRIMARY KEY,
  user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
  owner UUID REFERENCES auth.users(id) ON DELETE CASCADE,

  -- Theme settings
  theme_mode TEXT DEFAULT 'system',
  time_based_theme BOOLEAN DEFAULT false,

  -- Sort and display settings
  default_sort_order TEXT DEFAULT 'desc',
  default_sort_field TEXT DEFAULT 'created_at',
  items_per_page INTEGER DEFAULT 20,
  show_images BOOLEAN DEFAULT true,

  -- Sync settings
  auto_sync_enabled BOOLEAN DEFAULT true,
  sync_interval_minutes INTEGER DEFAULT 30,
  sync_on_startup BOOLEAN DEFAULT true,

  -- Business settings
  business_name TEXT DEFAULT 'DulhaHouse',
  business_address TEXT DEFAULT '',
  business_phone TEXT DEFAULT '',
  business_logo TEXT DEFAULT '',
  print_logo BOOLEAN DEFAULT false,
  job_sheet_logo BOOLEAN DEFAULT true,
  pdf_header_path TEXT DEFAULT '',
  order_start_counters JSONB DEFAULT '{}'::jsonb,
  currency TEXT DEFAULT 'PKR',
  date_format TEXT DEFAULT 'dd/MM/yyyy',
  time_format TEXT DEFAULT '24',
  print_header TEXT DEFAULT 'DulhaHouse Order Management',

  -- Notification settings
  notifications_enabled BOOLEAN DEFAULT true,
  sound_enabled BOOLEAN DEFAULT true,
  vibration_enabled BOOLEAN DEFAULT true,

  -- Language settings
  language TEXT DEFAULT 'en',

  -- Timestamps
  created_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),
  updated_at TIMESTAMP WITH TIME ZONE DEFAULT NOW(),

  -- Ensure one settings record per user
  UNIQUE(user_id)
);

-- Enable RLS on user_settings table
ALTER TABLE public.user_settings ENABLE ROW LEVEL SECURITY;

-- Policy: Users can only view their own settings
CREATE POLICY "Users can view own settings"
  ON public.user_settings FOR SELECT
  USING (auth.uid() = owner);

-- Policy: Users can only insert their own settings
CREATE POLICY "Users can insert own settings"
  ON public.user_settings FOR INSERT
  WITH CHECK (auth.uid() = owner);

-- Policy: Users can only update their own settings
CREATE POLICY "Users can update own settings"
  ON public.user_settings FOR UPDATE
  USING (auth.uid() = owner)
  WITH CHECK (auth.uid() = owner);

-- Policy: Users can only delete their own settings
CREATE POLICY "Users can delete own settings"
  ON public.user_settings FOR DELETE
  USING (auth.uid() = owner);

-- Create updated_at trigger
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$ language 'plpgsql';

CREATE TRIGGER update_user_settings_updated_at
  BEFORE UPDATE ON public.user_settings
  FOR EACH ROW EXECUTE FUNCTION update_updated_at_column();

-- =====================================================
-- Orders Table Setup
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

