-- Comprehensive RLS Fix Script
-- This script enables RLS on all tables and ensures proper policies exist

-- Enable RLS on all main tables
ALTER TABLE IF EXISTS public.orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE IF EXISTS public.garments ENABLE ROW LEVEL SECURITY;
ALTER TABLE IF EXISTS public.attachments ENABLE ROW LEVEL SECURITY;
ALTER TABLE IF EXISTS public.sync_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE IF EXISTS public.reminders ENABLE ROW LEVEL SECURITY;
ALTER TABLE IF EXISTS public.header_templates ENABLE ROW LEVEL SECURITY;
ALTER TABLE IF EXISTS public.header_cells ENABLE ROW LEVEL SECURITY;

-- Verify RLS is enabled (this will show which tables have RLS enabled)
-- Run this query separately to check:
-- SELECT tablename, rowsecurity 
-- FROM pg_tables 
-- WHERE schemaname = 'public' 
-- AND tablename IN ('orders', 'garments', 'attachments', 'sync_logs', 'reminders', 'header_templates', 'header_cells');

-- Note: After enabling RLS, make sure you have the necessary policies created
-- Otherwise users won't be able to access any data

-- Quick check for tables missing policies:
-- SELECT tablename 
-- FROM pg_tables 
-- WHERE schemaname = 'public' 
--   AND rowsecurity = true 
--   AND tablename NOT IN (
--     SELECT DISTINCT tablename 
--     FROM pg_policies 
--     WHERE schemaname = 'public'
--   );

