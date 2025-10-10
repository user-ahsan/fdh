-- Fix for upsert_order RPC function to properly cast remote_id from text to UUID
-- This fixes the error: "column remote_id is of type uuid but expression is of type text"
-- Run this in your Supabase SQL Editor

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
    -- FIX: Properly cast remote_id from text to UUID with validation
    CASE 
      WHEN payload->>'remote_id' IS NOT NULL AND payload->>'remote_id' ~ '^[0-9a-f]{8}-[0-9a-f]{4}-[1-5][0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$'
      THEN (payload->>'remote_id')::uuid
      ELSE NULL
    END,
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
    remote_id = COALESCE(EXCLUDED.remote_id, orders.remote_id),
    deleted = EXCLUDED.deleted,
    updated_at = NOW()
  RETURNING orders.id, orders.updated_at INTO order_id, updated_at_val;

  -- Return the order id and updated_at
  RETURN QUERY SELECT order_id, updated_at_val;
END;
$$;

