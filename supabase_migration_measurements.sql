-- Supabase Migration Script for Order-Level Measurements
-- Run this in your Supabase SQL Editor
-- This migration moves measurements from garments table to orders table

-- 1. Add measurements column to orders table
ALTER TABLE public.orders ADD COLUMN IF NOT EXISTS measurements JSONB DEFAULT '{}'::jsonb;

-- 2. Remove measurements column from garments table
-- Note: This will drop the column and any existing garment-level measurements
-- Ensure you have a backup if needed before running this
ALTER TABLE public.garments DROP COLUMN IF EXISTS measurements;

-- 3. Update the upsert_order function to handle measurements
CREATE OR REPLACE FUNCTION public.upsert_order(payload JSONB)
RETURNS TABLE(id UUID, updated_at TIMESTAMPTZ) 
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  l_id TEXT := payload->>'local_id';
  order_id UUID;
  updated_at_val TIMESTAMPTZ;
BEGIN
  -- Insert or update order
  INSERT INTO public.orders (
    local_id, order_number, customer_name, phone, address, 
    order_received_at, delivery_date, status, notes, measurements,
    total, paid, remaining, garments, attachments,
    sync_status, remote_id, deleted, owner, created_at, updated_at
  )
  VALUES (
    payload->>'local_id',
    payload->>'order_number',
    payload->>'customer_name',
    payload->>'phone',
    payload->>'address',
    (payload->>'order_received_at')::timestamptz,
    (payload->>'delivery_date')::date,
    COALESCE(payload->>'status', 'active'),
    payload->>'notes',
    COALESCE(payload->'measurements', '{}'::jsonb),
    COALESCE((payload->>'total')::decimal, 0.0),
    COALESCE((payload->>'paid')::decimal, 0.0),
    COALESCE((payload->>'remaining')::decimal, 0.0),
    COALESCE(payload->'garments', '[]'::jsonb),
    COALESCE(payload->'attachments', '[]'::jsonb),
    COALESCE(payload->>'sync_status', 'pending'),
    payload->>'remote_id',
    COALESCE((payload->>'deleted')::boolean, false),
    auth.uid(),
    COALESCE((payload->>'created_at')::timestamptz, NOW()),
    NOW()
  )
  ON CONFLICT (local_id) 
  DO UPDATE SET
    order_number = EXCLUDED.order_number,
    customer_name = EXCLUDED.customer_name,
    phone = EXCLUDED.phone,
    address = EXCLUDED.address,
    delivery_date = EXCLUDED.delivery_date,
    status = EXCLUDED.status,
    notes = EXCLUDED.notes,
    measurements = EXCLUDED.measurements,
    total = EXCLUDED.total,
    paid = EXCLUDED.paid,
    remaining = EXCLUDED.remaining,
    garments = EXCLUDED.garments,
    attachments = EXCLUDED.attachments,
    sync_status = EXCLUDED.sync_status,
    remote_id = EXCLUDED.remote_id,
    deleted = EXCLUDED.deleted,
    updated_at = NOW()
  RETURNING orders.id, orders.updated_at INTO order_id, updated_at_val;

  -- Return the order id and updated_at
  RETURN QUERY SELECT order_id, updated_at_val;
END;
$$;

-- 4. Add Long Gown garment type to built-in garment types
INSERT INTO public.garment_types (
  id, name, display_name, measurement_fields, measurement_labels,
  is_built_in, is_active, sort_order, owner, created_at, updated_at
) VALUES (
  'long_gown', 'long_gown', 'Long Gown',
  '[]'::jsonb,
  '{}'::jsonb,
  true, true, 9, NULL, NOW(), NOW()
)
ON CONFLICT (id) DO NOTHING;

-- 5. Create index on measurements for better performance
CREATE INDEX IF NOT EXISTS idx_orders_measurements ON public.orders USING GIN (measurements);

-- Migration complete!
-- Verify by checking:
-- SELECT column_name, data_type FROM information_schema.columns WHERE table_name = 'orders' AND column_name = 'measurements';
-- SELECT column_name FROM information_schema.columns WHERE table_name = 'garments' AND column_name = 'measurements';

