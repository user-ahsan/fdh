-- DulhaHouse Order Management System - Supabase Setup
-- Run this SQL script in your Supabase SQL editor
-- Updated to match current Flutter app data model

-- 1. Create tables

-- Orders table with all current fields
CREATE TABLE IF NOT EXISTS public.orders (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  local_id TEXT UNIQUE,
  order_number TEXT NOT NULL,
  customer_name TEXT NOT NULL,
  phone TEXT NOT NULL,
  address TEXT,
  order_received_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  delivery_date DATE NOT NULL,
  status TEXT NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'completed')),
  notes TEXT,
  total DECIMAL(10,2) NOT NULL DEFAULT 0.0,
  paid DECIMAL(10,2) NOT NULL DEFAULT 0.0,
  remaining DECIMAL(10,2) NOT NULL DEFAULT 0.0,
  garments JSONB DEFAULT '[]'::jsonb,
  attachments JSONB DEFAULT '[]'::jsonb,
  sync_status TEXT NOT NULL DEFAULT 'pending' CHECK (sync_status IN ('pending', 'synced', 'error')),
  remote_id UUID,
  deleted BOOLEAN NOT NULL DEFAULT FALSE,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  owner UUID REFERENCES auth.users(id) NOT NULL
);

-- Garments table (separate from orders for better normalization)
CREATE TABLE IF NOT EXISTS public.garments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id UUID REFERENCES public.orders(id) ON DELETE CASCADE NOT NULL,
  garment_type JSONB NOT NULL, -- Stores the full GarmentType object
  quantity INTEGER NOT NULL DEFAULT 1,
  measurements JSONB DEFAULT '{}'::jsonb,
  notes TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Attachments table for file management
CREATE TABLE IF NOT EXISTS public.attachments (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id UUID REFERENCES public.orders(id) ON DELETE CASCADE NOT NULL,
  file_name TEXT NOT NULL,
  file_path TEXT NOT NULL,
  mime_type TEXT NOT NULL,
  file_size INTEGER NOT NULL,
  uploaded BOOLEAN NOT NULL DEFAULT FALSE,
  remote_url TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Garment types table for custom garment types
CREATE TABLE IF NOT EXISTS public.garment_types (
  id TEXT PRIMARY KEY,
  name TEXT NOT NULL UNIQUE,
  display_name TEXT NOT NULL,
  measurement_fields JSONB NOT NULL DEFAULT '[]'::jsonb,
  measurement_labels JSONB NOT NULL DEFAULT '{}'::jsonb,
  is_built_in BOOLEAN NOT NULL DEFAULT FALSE,
  is_active BOOLEAN NOT NULL DEFAULT TRUE,
  sort_order INTEGER NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  owner UUID REFERENCES auth.users(id)
);

-- Sync logs table for tracking synchronization
CREATE TABLE IF NOT EXISTS public.sync_logs (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  order_id UUID REFERENCES public.orders(id) ON DELETE CASCADE NOT NULL,
  status TEXT NOT NULL,
  error_message TEXT,
  attempt_count INTEGER NOT NULL DEFAULT 0,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  last_attempt_at TIMESTAMPTZ
);

-- Settings table for user preferences
CREATE TABLE IF NOT EXISTS public.user_settings (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id UUID REFERENCES auth.users(id) NOT NULL UNIQUE,
  theme_mode TEXT NOT NULL DEFAULT 'system' CHECK (theme_mode IN ('light', 'dark', 'system')),
  accent_color TEXT NOT NULL DEFAULT '#2196F3',
  primary_color TEXT NOT NULL DEFAULT '#1976D2',
  default_sort_order TEXT NOT NULL DEFAULT 'desc' CHECK (default_sort_order IN ('asc', 'desc')),
  default_sort_field TEXT NOT NULL DEFAULT 'created_at',
  items_per_page INTEGER NOT NULL DEFAULT 20 CHECK (items_per_page BETWEEN 10 AND 100),
  measurement_units TEXT NOT NULL DEFAULT 'inches' CHECK (measurement_units IN ('inches', 'cm')),
  auto_sync_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  sync_interval_minutes INTEGER NOT NULL DEFAULT 15 CHECK (sync_interval_minutes BETWEEN 5 AND 1440),
  wifi_only_sync BOOLEAN NOT NULL DEFAULT FALSE,
  sync_on_startup BOOLEAN NOT NULL DEFAULT TRUE,
  notifications_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  business_name TEXT,
  business_address TEXT,
  business_phone TEXT,
  business_logo TEXT,
  print_logo BOOLEAN NOT NULL DEFAULT FALSE,
  pdf_header_path TEXT,
  order_start_counters JSONB DEFAULT '{}'::jsonb,
  currency TEXT DEFAULT 'PKR',
  date_format TEXT DEFAULT 'dd/MM/yyyy',
  time_format TEXT DEFAULT '24',
  print_header TEXT,
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- 2. Create indices for performance
CREATE INDEX IF NOT EXISTS idx_orders_owner ON public.orders(owner);
CREATE INDEX IF NOT EXISTS idx_orders_local_id ON public.orders(local_id);
CREATE INDEX IF NOT EXISTS idx_orders_order_number ON public.orders(order_number);
CREATE INDEX IF NOT EXISTS idx_orders_delivery_date ON public.orders(delivery_date);
CREATE INDEX IF NOT EXISTS idx_orders_status ON public.orders(status);
CREATE INDEX IF NOT EXISTS idx_orders_sync_status ON public.orders(sync_status);
CREATE INDEX IF NOT EXISTS idx_orders_deleted ON public.orders(deleted);
CREATE INDEX IF NOT EXISTS idx_orders_created_at ON public.orders(created_at);
CREATE INDEX IF NOT EXISTS idx_orders_updated_at ON public.orders(updated_at);

CREATE INDEX IF NOT EXISTS idx_garments_order_id ON public.garments(order_id);
CREATE INDEX IF NOT EXISTS idx_garments_created_at ON public.garments(created_at);

CREATE INDEX IF NOT EXISTS idx_attachments_order_id ON public.attachments(order_id);
CREATE INDEX IF NOT EXISTS idx_attachments_uploaded ON public.attachments(uploaded);
CREATE INDEX IF NOT EXISTS idx_attachments_created_at ON public.attachments(created_at);

CREATE INDEX IF NOT EXISTS idx_garment_types_owner ON public.garment_types(owner);
CREATE INDEX IF NOT EXISTS idx_garment_types_is_built_in ON public.garment_types(is_built_in);
CREATE INDEX IF NOT EXISTS idx_garment_types_is_active ON public.garment_types(is_active);
CREATE INDEX IF NOT EXISTS idx_garment_types_sort_order ON public.garment_types(sort_order);

CREATE INDEX IF NOT EXISTS idx_sync_logs_order_id ON public.sync_logs(order_id);
CREATE INDEX IF NOT EXISTS idx_sync_logs_status ON public.sync_logs(status);
CREATE INDEX IF NOT EXISTS idx_sync_logs_created_at ON public.sync_logs(created_at);

CREATE INDEX IF NOT EXISTS idx_user_settings_user_id ON public.user_settings(user_id);

-- 3. Enable RLS on all tables
ALTER TABLE public.orders ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.garments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.attachments ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.garment_types ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.sync_logs ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.user_settings ENABLE ROW LEVEL SECURITY;

-- 4. Create RLS policies

-- Orders policies
CREATE POLICY "Users can insert own orders" ON public.orders
  FOR INSERT WITH CHECK (owner = auth.uid());

CREATE POLICY "Users can select own orders" ON public.orders
  FOR SELECT USING (owner = auth.uid());

CREATE POLICY "Users can update own orders" ON public.orders
  FOR UPDATE USING (owner = auth.uid()) WITH CHECK (owner = auth.uid());

CREATE POLICY "Users can delete own orders" ON public.orders
  FOR DELETE USING (owner = auth.uid());

-- Garments policies
CREATE POLICY "Users can manage garments for own orders" ON public.garments
  FOR ALL USING (
    EXISTS (
      SELECT 1 FROM public.orders 
      WHERE orders.id = garments.order_id 
      AND orders.owner = auth.uid()
    )
  );

-- Attachments policies
CREATE POLICY "Users can manage attachments for own orders" ON public.attachments
  FOR ALL USING (
    EXISTS (
      SELECT 1 FROM public.orders 
      WHERE orders.id = attachments.order_id 
      AND orders.owner = auth.uid()
    )
  );

-- Garment types policies
CREATE POLICY "Users can insert own garment types" ON public.garment_types
  FOR INSERT WITH CHECK (owner = auth.uid());

CREATE POLICY "Users can select garment types" ON public.garment_types
  FOR SELECT USING (owner = auth.uid() OR is_built_in = true OR owner IS NULL);

CREATE POLICY "Users can update own garment types" ON public.garment_types
  FOR UPDATE USING (owner = auth.uid()) WITH CHECK (owner = auth.uid());

CREATE POLICY "Users can delete own garment types" ON public.garment_types
  FOR DELETE USING (owner = auth.uid() AND is_built_in = false);

-- Sync logs policies
CREATE POLICY "Users can manage sync logs for own orders" ON public.sync_logs
  FOR ALL USING (
    EXISTS (
      SELECT 1 FROM public.orders 
      WHERE orders.id = sync_logs.order_id 
      AND orders.owner = auth.uid()
    )
  );

-- User settings policies
CREATE POLICY "Users can manage own settings" ON public.user_settings
  FOR ALL USING (user_id = auth.uid());

-- 5. Create RPC functions

-- Upsert order function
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
    order_received_at, delivery_date, status, notes,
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
    COALESCE((payload->>'total')::decimal, 0.0),
    COALESCE((payload->>'paid')::decimal, 0.0),
    COALESCE((payload->>'remaining')::decimal, 0.0),
    COALESCE(payload->'garments', '[]'::jsonb),
    COALESCE(payload->'attachments', '[]'::jsonb),
    COALESCE(payload->>'sync_status', 'pending'),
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

-- Upsert garment type function
CREATE OR REPLACE FUNCTION public.upsert_garment_type(payload JSONB)
RETURNS TABLE(id TEXT, updated_at TIMESTAMPTZ) 
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  garment_type_id TEXT := payload->>'id';
  updated_at_val TIMESTAMPTZ;
BEGIN
  -- Insert or update garment type
  INSERT INTO public.garment_types (
    id, name, display_name, measurement_fields, measurement_labels,
    is_built_in, is_active, sort_order, owner, created_at, updated_at
  )
  VALUES (
    payload->>'id',
    payload->>'name',
    payload->>'display_name',
    COALESCE(payload->'measurement_fields', '[]'::jsonb),
    COALESCE(payload->'measurement_labels', '{}'::jsonb),
    COALESCE((payload->>'is_built_in')::boolean, false),
    COALESCE((payload->>'is_active')::boolean, true),
    COALESCE((payload->>'sort_order')::integer, 0),
    auth.uid(),
    COALESCE((payload->>'created_at')::timestamptz, NOW()),
    NOW()
  )
  ON CONFLICT (id) 
  DO UPDATE SET
    name = EXCLUDED.name,
    display_name = EXCLUDED.display_name,
    measurement_fields = EXCLUDED.measurement_fields,
    measurement_labels = EXCLUDED.measurement_labels,
    is_active = EXCLUDED.is_active,
    sort_order = EXCLUDED.sort_order,
    updated_at = NOW()
  RETURNING garment_types.id, garment_types.updated_at INTO garment_type_id, updated_at_val;

  -- Return the garment type id and updated_at
  RETURN QUERY SELECT garment_type_id, updated_at_val;
END;
$$;

-- Upsert user settings function
CREATE OR REPLACE FUNCTION public.upsert_user_settings(payload JSONB)
RETURNS TABLE(id UUID, updated_at TIMESTAMPTZ) 
LANGUAGE plpgsql
SECURITY DEFINER
AS $$
DECLARE
  settings_id UUID;
  updated_at_val TIMESTAMPTZ;
BEGIN
  -- Insert or update user settings
  INSERT INTO public.user_settings (
    user_id, theme_mode, accent_color, primary_color, default_sort_order,
    default_sort_field, items_per_page, measurement_units, auto_sync_enabled,
    sync_interval_minutes, wifi_only_sync, sync_on_startup, notifications_enabled,
    business_name, business_address, business_phone, business_logo,
    print_logo, pdf_header_path, order_start_counters, currency,
    date_format, time_format, print_header,
    created_at, updated_at
  )
  VALUES (
    auth.uid(),
    COALESCE(payload->>'theme_mode', 'system'),
    COALESCE(payload->>'accent_color', '#2196F3'),
    COALESCE(payload->>'primary_color', '#1976D2'),
    COALESCE(payload->>'default_sort_order', 'desc'),
    COALESCE(payload->>'default_sort_field', 'created_at'),
    COALESCE((payload->>'items_per_page')::integer, 20),
    COALESCE(payload->>'measurement_units', 'inches'),
    COALESCE((payload->>'auto_sync_enabled')::boolean, true),
    COALESCE((payload->>'sync_interval_minutes')::integer, 15),
    COALESCE((payload->>'wifi_only_sync')::boolean, false),
    COALESCE((payload->>'sync_on_startup')::boolean, true),
    COALESCE((payload->>'notifications_enabled')::boolean, true),
    payload->>'business_name',
    payload->>'business_address',
    payload->>'business_phone',
    payload->>'business_logo',
    COALESCE((payload->>'print_logo')::boolean, false),
    payload->>'pdf_header_path',
    COALESCE(payload->'order_start_counters', '{}'::jsonb),
    COALESCE(payload->>'currency', 'PKR'),
    COALESCE(payload->>'date_format', 'dd/MM/yyyy'),
    COALESCE(payload->>'time_format', '24'),
    payload->>'print_header',
    COALESCE((payload->>'created_at')::timestamptz, NOW()),
    NOW()
  )
  ON CONFLICT (user_id) 
  DO UPDATE SET
    theme_mode = EXCLUDED.theme_mode,
    accent_color = EXCLUDED.accent_color,
    primary_color = EXCLUDED.primary_color,
    default_sort_order = EXCLUDED.default_sort_order,
    default_sort_field = EXCLUDED.default_sort_field,
    items_per_page = EXCLUDED.items_per_page,
    measurement_units = EXCLUDED.measurement_units,
    auto_sync_enabled = EXCLUDED.auto_sync_enabled,
    sync_interval_minutes = EXCLUDED.sync_interval_minutes,
    wifi_only_sync = EXCLUDED.wifi_only_sync,
    sync_on_startup = EXCLUDED.sync_on_startup,
    notifications_enabled = EXCLUDED.notifications_enabled,
    business_name = EXCLUDED.business_name,
    business_address = EXCLUDED.business_address,
    business_phone = EXCLUDED.business_phone,
    business_logo = EXCLUDED.business_logo,
    print_logo = EXCLUDED.print_logo,
    pdf_header_path = EXCLUDED.pdf_header_path,
    order_start_counters = EXCLUDED.order_start_counters,
    currency = EXCLUDED.currency,
    date_format = EXCLUDED.date_format,
    time_format = EXCLUDED.time_format,
    print_header = EXCLUDED.print_header,
    updated_at = NOW()
  RETURNING user_settings.id, user_settings.updated_at INTO settings_id, updated_at_val;

  -- Return the settings id and updated_at
  RETURN QUERY SELECT settings_id, updated_at_val;
END;
$$;

-- 6. Insert built-in garment types
INSERT INTO public.garment_types (
  id, name, display_name, measurement_fields, measurement_labels,
  is_built_in, is_active, sort_order, owner, created_at, updated_at
) VALUES 
  (
    'sherwani', 'sherwani', 'Sherwani',
    '["chest", "waist", "shoulder", "arm_length", "neck", "length", "sleeve_length"]'::jsonb,
    '{"chest": "Chest (inches)", "waist": "Waist (inches)", "shoulder": "Shoulder (inches)", "arm_length": "Arm Length (inches)", "neck": "Neck (inches)", "length": "Length (inches)", "sleeve_length": "Sleeve Length (inches)"}'::jsonb,
    true, true, 1, NULL, NOW(), NOW()
  ),
  (
    'waistcoat', 'waistcoat', 'Waistcoat',
    '["chest", "waist", "shoulder", "arm_length", "neck", "length", "sleeve_length"]'::jsonb,
    '{"chest": "Chest (inches)", "waist": "Waist (inches)", "shoulder": "Shoulder (inches)", "arm_length": "Arm Length (inches)", "neck": "Neck (inches)", "length": "Length (inches)", "sleeve_length": "Sleeve Length (inches)"}'::jsonb,
    true, true, 2, NULL, NOW(), NOW()
  ),
  (
    'shirt', 'shirt', 'Shirt',
    '["chest", "waist", "shoulder", "arm_length", "neck", "length", "sleeve_length"]'::jsonb,
    '{"chest": "Chest (inches)", "waist": "Waist (inches)", "shoulder": "Shoulder (inches)", "arm_length": "Arm Length (inches)", "neck": "Neck (inches)", "length": "Length (inches)", "sleeve_length": "Sleeve Length (inches)"}'::jsonb,
    true, true, 3, NULL, NOW(), NOW()
  ),
  (
    'trouser', 'trouser', 'Trouser',
    '["waist", "thigh", "length", "bottom_round", "knee_width", "inseam"]'::jsonb,
    '{"waist": "Waist (inches)", "thigh": "Thigh (inches)", "length": "Length (inches)", "bottom_round": "Bottom Round (inches)", "knee_width": "Knee Width (inches)", "inseam": "Inseam (inches)"}'::jsonb,
    true, true, 4, NULL, NOW(), NOW()
  ),
  (
    'coat', 'coat', 'Coat',
    '["chest", "waist", "shoulder", "arm_length", "neck", "length", "sleeve_length"]'::jsonb,
    '{"chest": "Chest (inches)", "waist": "Waist (inches)", "shoulder": "Shoulder (inches)", "arm_length": "Arm Length (inches)", "neck": "Neck (inches)", "length": "Length (inches)", "sleeve_length": "Sleeve Length (inches)"}'::jsonb,
    true, true, 5, NULL, NOW(), NOW()
  ),
  (
    'other', 'other', 'Other',
    '["chest", "waist", "shoulder", "length"]'::jsonb,
    '{"chest": "Chest (inches)", "waist": "Waist (inches)", "shoulder": "Shoulder (inches)", "length": "Length (inches)"}'::jsonb,
    true, true, 6, NULL, NOW(), NOW()
  )
ON CONFLICT (id) DO NOTHING;

-- 7. Create storage bucket for attachments (run this in the Storage section)
-- INSERT INTO storage.buckets (id, name, public) VALUES ('order-attachments', 'order-attachments', false);

-- 8. Create storage policies for attachments bucket
-- CREATE POLICY "Users can upload attachments" ON storage.objects
--   FOR INSERT WITH CHECK (bucket_id = 'order-attachments' AND auth.uid()::text = (storage.foldername(name))[1]);

-- CREATE POLICY "Users can view own attachments" ON storage.objects
--   FOR SELECT USING (bucket_id = 'order-attachments' AND auth.uid()::text = (storage.foldername(name))[1]);

-- CREATE POLICY "Users can update own attachments" ON storage.objects
--   FOR UPDATE USING (bucket_id = 'order-attachments' AND auth.uid()::text = (storage.foldername(name))[1]);

-- CREATE POLICY "Users can delete own attachments" ON storage.objects
--   FOR DELETE USING (bucket_id = 'order-attachments' AND auth.uid()::text = (storage.foldername(name))[1]);

-- 9. Create triggers for updated_at timestamps
CREATE OR REPLACE FUNCTION public.update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

CREATE TRIGGER update_orders_updated_at
  BEFORE UPDATE ON public.orders
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

CREATE TRIGGER update_garments_updated_at
  BEFORE UPDATE ON public.garments
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

CREATE TRIGGER update_attachments_updated_at
  BEFORE UPDATE ON public.attachments
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

CREATE TRIGGER update_garment_types_updated_at
  BEFORE UPDATE ON public.garment_types
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

CREATE TRIGGER update_user_settings_updated_at
  BEFORE UPDATE ON public.user_settings
  FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();

-- 10. Create views for easier querying

-- Active orders view
CREATE OR REPLACE VIEW public.active_orders AS
SELECT * FROM public.orders 
WHERE status = 'active' AND deleted = false;

-- Completed orders view
CREATE OR REPLACE VIEW public.completed_orders AS
SELECT * FROM public.orders 
WHERE status = 'completed' AND deleted = false;

-- Orders with garment count view
CREATE OR REPLACE VIEW public.orders_with_garment_count AS
SELECT 
  o.*,
  COALESCE(garment_counts.garment_count, 0) as garment_count
FROM public.orders o
LEFT JOIN (
  SELECT 
    order_id, 
    COUNT(*) as garment_count
  FROM public.garments 
  GROUP BY order_id
) garment_counts ON o.id = garment_counts.order_id;

-- 11. Grant necessary permissions
GRANT USAGE ON SCHEMA public TO authenticated;
GRANT ALL ON ALL TABLES IN SCHEMA public TO authenticated;
GRANT ALL ON ALL SEQUENCES IN SCHEMA public TO authenticated;
GRANT ALL ON ALL FUNCTIONS IN SCHEMA public TO authenticated;

-- 12. Create indexes for common queries
CREATE INDEX IF NOT EXISTS idx_orders_status_delivery_date ON public.orders(status, delivery_date);
CREATE INDEX IF NOT EXISTS idx_orders_owner_status ON public.orders(owner, status);
CREATE INDEX IF NOT EXISTS idx_orders_created_at_desc ON public.orders(created_at DESC);
CREATE INDEX IF NOT EXISTS idx_garment_types_active_sort ON public.garment_types(is_active, sort_order);

-- Setup complete!
-- You can now use the following functions in your Flutter app:
-- - public.upsert_order(payload JSONB)
-- - public.upsert_garment_type(payload JSONB) 
-- - public.upsert_user_settings(payload JSONB)