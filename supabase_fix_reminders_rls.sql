-- Fix for reminders table - Enable Row Level Security
-- This migration fixes the RLS issue for the reminders table

-- Enable Row Level Security on reminders table
ALTER TABLE public.reminders ENABLE ROW LEVEL SECURITY;

-- If policies don't exist, create them
-- Policy for viewing reminders (users can only see their own reminders)
DO $$ 
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies 
    WHERE tablename = 'reminders' 
    AND policyname = 'Users can view their own reminders'
  ) THEN
    CREATE POLICY "Users can view their own reminders"
      ON public.reminders FOR SELECT
      USING (
        auth.uid() IN (
          SELECT owner FROM orders WHERE orders.id = reminders.order_id
        )
      );
  END IF;
END $$;

-- Policy for inserting reminders
DO $$ 
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies 
    WHERE tablename = 'reminders' 
    AND policyname = 'Users can insert their own reminders'
  ) THEN
    CREATE POLICY "Users can insert their own reminders"
      ON public.reminders FOR INSERT
      WITH CHECK (
        auth.uid() IN (
          SELECT owner FROM orders WHERE orders.id = reminders.order_id
        )
      );
  END IF;
END $$;

-- Policy for updating reminders
DO $$ 
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies 
    WHERE tablename = 'reminders' 
    AND policyname = 'Users can update their own reminders'
  ) THEN
    CREATE POLICY "Users can update their own reminders"
      ON public.reminders FOR UPDATE
      USING (
        auth.uid() IN (
          SELECT owner FROM orders WHERE orders.id = reminders.order_id
        )
      );
  END IF;
END $$;

-- Policy for deleting reminders
DO $$ 
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies 
    WHERE tablename = 'reminders' 
    AND policyname = 'Users can delete their own reminders'
  ) THEN
    CREATE POLICY "Users can delete their own reminders"
      ON public.reminders FOR DELETE
      USING (
        auth.uid() IN (
          SELECT owner FROM orders WHERE orders.id = reminders.order_id
        )
      );
  END IF;
END $$;

-- Grant necessary permissions
GRANT ALL ON public.reminders TO authenticated;

-- Add comment for documentation
COMMENT ON TABLE public.reminders IS 'Stores order reminders with RLS enabled for user data isolation';

