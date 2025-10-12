-- =====================================================
-- Garments to Orders JSONB Migration - Supabase Schema Update
-- =====================================================
-- Execute this script in your Supabase SQL Editor
-- to migrate garments from separate table to orders.garments JSONB column
-- =====================================================

-- Step 1: Add garments column to orders table
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS garments JSONB DEFAULT '[]'::jsonb;

-- Step 2: Migrate existing garments data (if garments table exists)
DO $$
BEGIN
    -- Check if garments table exists
    IF EXISTS (SELECT FROM information_schema.tables WHERE table_schema = 'public' AND table_name = 'garments') THEN
        -- Migrate existing garments data to orders.garments column
        UPDATE public.orders SET garments = COALESCE((
            SELECT jsonb_agg(
                jsonb_build_object(
                    'id', g.id,
                    'type', g.type,
                    'garmentType', g.garment_type,
                    'measurements', g.measurements,
                    'quantity', g.quantity,
                    'rate', g.rate,
                    'notes', g.notes,
                    'createdAt', g.created_at,
                    'updatedAt', g.updated_at
                )
            )
            FROM public.garments g
            WHERE g.order_id = orders.id
        ), '[]'::jsonb);

        -- Drop the garments table after migration
        DROP TABLE public.garments;
        
        RAISE NOTICE 'Garments table migrated and dropped successfully';
    ELSE
        RAISE NOTICE 'Garments table does not exist, migration not needed';
    END IF;
END $$;

-- Step 3: Create index on garments JSONB column for better performance
CREATE INDEX IF NOT EXISTS idx_orders_garments_gin ON public.orders USING GIN (garments);

-- Step 4: Verify the migration
SELECT 
    COUNT(*) as total_orders,
    COUNT(*) FILTER (WHERE garments IS NOT NULL AND garments != '[]'::jsonb) as orders_with_garments,
    AVG(jsonb_array_length(garments)) as avg_garments_per_order
FROM public.orders
WHERE deleted = false;

-- =====================================================
-- Migration Complete
-- =====================================================
-- Next steps:
-- 1. Verify the query above shows expected results
-- 2. Test your Flutter app with the new structure
-- 3. Update any API endpoints or functions that referenced garments table
-- =====================================================
