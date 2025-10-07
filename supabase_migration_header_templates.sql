-- Migration for Header Templates Feature
-- This migration creates tables for customizable PDF header templates

-- Create header_templates table
CREATE TABLE IF NOT EXISTS header_templates (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  owner UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  name TEXT NOT NULL,
  is_default BOOLEAN DEFAULT FALSE,
  height_mm REAL DEFAULT 50.0,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Create header_cells table
CREATE TABLE IF NOT EXISTS header_cells (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  template_id UUID NOT NULL REFERENCES header_templates(id) ON DELETE CASCADE,
  type TEXT NOT NULL CHECK (type IN ('text', 'businessField', 'logo')),
  x REAL NOT NULL,
  y REAL NOT NULL,
  width REAL NOT NULL,
  height REAL NOT NULL,
  content TEXT,
  business_field_key TEXT,
  text_align TEXT DEFAULT 'left' CHECK (text_align IN ('left', 'center', 'right', 'justify')),
  font_size REAL DEFAULT 14.0,
  bold BOOLEAN DEFAULT FALSE,
  italic BOOLEAN DEFAULT FALSE,
  background_color TEXT,
  text_color TEXT,
  border_color TEXT,
  border_width REAL DEFAULT 0.0,
  border_top BOOLEAN DEFAULT FALSE,
  border_right BOOLEAN DEFAULT FALSE,
  border_bottom BOOLEAN DEFAULT FALSE,
  border_left BOOLEAN DEFAULT FALSE,
  padding_top REAL DEFAULT 2.0,
  padding_right REAL DEFAULT 4.0,
  padding_bottom REAL DEFAULT 2.0,
  padding_left REAL DEFAULT 4.0,
  opacity REAL DEFAULT 1.0 CHECK (opacity >= 0 AND opacity <= 1),
  z_index INTEGER DEFAULT 0,
  visibility_condition JSONB,
  created_at TIMESTAMPTZ DEFAULT NOW(),
  updated_at TIMESTAMPTZ DEFAULT NOW()
);

-- Create indexes for better query performance
CREATE INDEX IF NOT EXISTS idx_header_templates_owner ON header_templates(owner);
CREATE INDEX IF NOT EXISTS idx_header_templates_is_default ON header_templates(owner, is_default) WHERE is_default = TRUE;
CREATE INDEX IF NOT EXISTS idx_header_cells_template_id ON header_cells(template_id);
CREATE INDEX IF NOT EXISTS idx_header_cells_z_index ON header_cells(template_id, z_index);

-- Enable Row Level Security
ALTER TABLE header_templates ENABLE ROW LEVEL SECURITY;
ALTER TABLE header_cells ENABLE ROW LEVEL SECURITY;

-- Policies for header_templates
CREATE POLICY "Users can view their own header templates"
  ON header_templates FOR SELECT
  USING (auth.uid() = owner);

CREATE POLICY "Users can insert their own header templates"
  ON header_templates FOR INSERT
  WITH CHECK (auth.uid() = owner);

CREATE POLICY "Users can update their own header templates"
  ON header_templates FOR UPDATE
  USING (auth.uid() = owner);

CREATE POLICY "Users can delete their own header templates"
  ON header_templates FOR DELETE
  USING (auth.uid() = owner);

-- Policies for header_cells
CREATE POLICY "Users can view cells of their templates"
  ON header_cells FOR SELECT
  USING (
    EXISTS (
      SELECT 1 FROM header_templates
      WHERE header_templates.id = header_cells.template_id
      AND header_templates.owner = auth.uid()
    )
  );

CREATE POLICY "Users can insert cells for their templates"
  ON header_cells FOR INSERT
  WITH CHECK (
    EXISTS (
      SELECT 1 FROM header_templates
      WHERE header_templates.id = header_cells.template_id
      AND header_templates.owner = auth.uid()
    )
  );

CREATE POLICY "Users can update cells of their templates"
  ON header_cells FOR UPDATE
  USING (
    EXISTS (
      SELECT 1 FROM header_templates
      WHERE header_templates.id = header_cells.template_id
      AND header_templates.owner = auth.uid()
    )
  );

CREATE POLICY "Users can delete cells of their templates"
  ON header_cells FOR DELETE
  USING (
    EXISTS (
      SELECT 1 FROM header_templates
      WHERE header_templates.id = header_cells.template_id
      AND header_templates.owner = auth.uid()
    )
  );

-- Function to update updated_at timestamp
CREATE OR REPLACE FUNCTION update_updated_at_column()
RETURNS TRIGGER AS $$
BEGIN
  NEW.updated_at = NOW();
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Triggers for automatic updated_at
CREATE TRIGGER update_header_templates_updated_at
  BEFORE UPDATE ON header_templates
  FOR EACH ROW
  EXECUTE FUNCTION update_updated_at_column();

CREATE TRIGGER update_header_cells_updated_at
  BEFORE UPDATE ON header_cells
  FOR EACH ROW
  EXECUTE FUNCTION update_updated_at_column();

-- Function to ensure only one default template per user
CREATE OR REPLACE FUNCTION enforce_single_default_template()
RETURNS TRIGGER AS $$
BEGIN
  IF NEW.is_default = TRUE THEN
    UPDATE header_templates
    SET is_default = FALSE
    WHERE owner = NEW.owner
      AND id != NEW.id
      AND is_default = TRUE;
  END IF;
  RETURN NEW;
END;
$$ LANGUAGE plpgsql;

-- Trigger to enforce single default
CREATE TRIGGER enforce_single_default_before_insert
  BEFORE INSERT ON header_templates
  FOR EACH ROW
  WHEN (NEW.is_default = TRUE)
  EXECUTE FUNCTION enforce_single_default_template();

CREATE TRIGGER enforce_single_default_before_update
  BEFORE UPDATE ON header_templates
  FOR EACH ROW
  WHEN (NEW.is_default = TRUE AND (OLD.is_default IS DISTINCT FROM NEW.is_default))
  EXECUTE FUNCTION enforce_single_default_template();

-- Grant permissions
GRANT ALL ON header_templates TO authenticated;
GRANT ALL ON header_cells TO authenticated;

-- Comments for documentation
COMMENT ON TABLE header_templates IS 'Stores customizable header templates for PDF receipts';
COMMENT ON TABLE header_cells IS 'Stores individual cells within header templates';
COMMENT ON COLUMN header_templates.is_default IS 'Only one template can be default per user';
COMMENT ON COLUMN header_cells.type IS 'Cell type: text (custom text), businessField (business info), or logo';
COMMENT ON COLUMN header_cells.visibility_condition IS 'JSON object defining when this cell should be visible';

