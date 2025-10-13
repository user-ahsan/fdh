-- =====================================================
-- Fix Measurements Schema Type Mismatch
-- =====================================================
-- This script fixes the type mismatch between local SQLite (TEXT) 
-- and Supabase (JSONB) for the measurements column
-- =====================================================

-- Step 1: Check current measurements column type
SELECT 
    column_name, 
    data_type, 
    is_nullable,
    column_default
FROM information_schema.columns 
WHERE table_name = 'orders' 
    AND column_name = 'measurements'
    AND table_schema = 'public';

-- Step 2: If measurements column exists as JSONB, convert to TEXT
-- This preserves existing data while changing the type
DO $$
BEGIN
    -- Check if measurements column exists and is JSONB
    IF EXISTS (
        SELECT 1 FROM information_schema.columns 
        WHERE table_name = 'orders' 
            AND column_name = 'measurements' 
            AND data_type = 'jsonb'
            AND table_schema = 'public'
    ) THEN
        -- Step 2a: Drop dependent views first
        DROP VIEW IF EXISTS public.active_orders CASCADE;
        DROP VIEW IF EXISTS public.completed_orders CASCADE;
        RAISE NOTICE 'Dropped dependent views: active_orders, completed_orders';
        
        -- Step 2b: Convert JSONB to TEXT by creating a new column, copying data, dropping old, renaming
        ALTER TABLE public.orders ADD COLUMN measurements_text TEXT;
        
        -- Copy JSONB data as TEXT (PostgreSQL will automatically convert JSONB to text)
        UPDATE public.orders 
        SET measurements_text = measurements::text 
        WHERE measurements IS NOT NULL;
        
        -- Drop the old JSONB column
        ALTER TABLE public.orders DROP COLUMN measurements;
        
        -- Rename the new column to measurements
        ALTER TABLE public.orders RENAME COLUMN measurements_text TO measurements;
        
        RAISE NOTICE 'Successfully converted measurements column from JSONB to TEXT';
        
        -- Step 2d: Clean up double-encoded JSON data
        RAISE NOTICE 'Cleaning up double-encoded JSON data...';
        UPDATE public.orders
        SET measurements = CASE 
            -- Handle null values
            WHEN measurements IS NULL THEN NULL
            -- Handle double-encoded JSON strings (fix the problematic format)
            WHEN measurements LIKE '"%"' THEN 
                -- Remove outer quotes and unescape inner quotes
                regexp_replace(
                    regexp_replace(measurements, '^"(.*)"$', '\1'),
                    '\\"', '"', 'g'
                )
            -- Handle regular JSON (keep as is)
            ELSE measurements
        END
        WHERE measurements IS NOT NULL;
        
        RAISE NOTICE 'Double-encoded JSON data cleaned up';
        
        -- Step 2c: Recreate the views
        CREATE VIEW public.active_orders AS
        SELECT * FROM public.orders 
        WHERE status = 'active' AND deleted = false;
        
        CREATE VIEW public.completed_orders AS
        SELECT * FROM public.orders 
        WHERE status = 'completed' AND deleted = false;
        
        RAISE NOTICE 'Recreated views: active_orders, completed_orders';
        
    ELSE
        RAISE NOTICE 'Measurements column does not exist or is not JSONB type';
    END IF;
END $$;

-- Step 3: If measurements column doesn't exist, create it as TEXT
DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1 FROM information_schema.columns 
        WHERE table_name = 'orders' 
            AND column_name = 'measurements'
            AND table_schema = 'public'
    ) THEN
        ALTER TABLE public.orders ADD COLUMN measurements TEXT;
        RAISE NOTICE 'Created measurements column as TEXT';
    END IF;
END $$;

-- Step 4: Verify the final schema
SELECT 
    column_name, 
    data_type, 
    is_nullable,
    column_default
FROM information_schema.columns 
WHERE table_name = 'orders' 
    AND column_name = 'measurements'
    AND table_schema = 'public';

-- Step 5: Verify views were recreated properly
SELECT 
    schemaname,
    viewname,
    definition
FROM pg_views 
WHERE schemaname = 'public' 
    AND viewname IN ('active_orders', 'completed_orders');

-- Step 6: Test data integrity (optional)
-- This query shows sample measurements data to verify conversion worked
SELECT 
    id,
    order_number,
    measurements,
    CASE 
        WHEN measurements IS NULL THEN 'NULL'
        WHEN measurements = '' THEN 'EMPTY'
        WHEN measurements = '{}' THEN 'EMPTY_OBJECT'
        WHEN measurements LIKE '"%"' THEN 'DOUBLE_ENCODED'
        ELSE 'PROPER_JSON'
    END as measurements_status
FROM public.orders 
WHERE measurements IS NOT NULL 
LIMIT 5;

-- =====================================================
-- Success! Measurements column is now TEXT type
-- =====================================================
-- The local Flutter app can now sync measurements data
-- without type conversion errors
-- =====================================================
