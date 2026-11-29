-- Avenize structural CRM primitives inspired by Twenty's object/field/relation/view model.
-- This metadata layer does NOT replace domain tables.
CREATE TABLE IF NOT EXISTS business_objects (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id UUID NOT NULL REFERENCES businesses(id) ON DELETE CASCADE,
  key TEXT NOT NULL, label TEXT NOT NULL, plural_label TEXT NOT NULL,
  description TEXT, icon TEXT, source_table TEXT NOT NULL,
  open_record_in TEXT NOT NULL DEFAULT 'side_panel' CHECK (open_record_in IN ('side_panel','record_page')),
  is_system BOOLEAN NOT NULL DEFAULT FALSE, is_enabled BOOLEAN NOT NULL DEFAULT TRUE,
  metadata JSONB NOT NULL DEFAULT '{}', created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(), UNIQUE (business_id, key)
);
CREATE TABLE IF NOT EXISTS business_object_fields (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  business_object_id UUID NOT NULL REFERENCES business_objects(id) ON DELETE CASCADE,
  key TEXT NOT NULL, label TEXT NOT NULL,
  field_type TEXT NOT NULL CHECK (field_type IN ('text','long_text','number','currency','date','datetime','boolean','select','multi_select','email','phone','url','relation')),
  required BOOLEAN NOT NULL DEFAULT FALSE, is_system BOOLEAN NOT NULL DEFAULT FALSE,
  is_visible BOOLEAN NOT NULL DEFAULT TRUE, is_filterable BOOLEAN NOT NULL DEFAULT TRUE,
  is_sortable BOOLEAN NOT NULL DEFAULT TRUE, options JSONB NOT NULL DEFAULT '[]',
  validation JSONB NOT NULL DEFAULT '{}', position INTEGER NOT NULL DEFAULT 0,
  metadata JSONB NOT NULL DEFAULT '{}', created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(), UNIQUE (business_object_id, key)
);
CREATE TABLE IF NOT EXISTS business_object_relations (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id UUID NOT NULL REFERENCES businesses(id) ON DELETE CASCADE,
  source_object_id UUID NOT NULL REFERENCES business_objects(id) ON DELETE CASCADE,
  target_object_id UUID NOT NULL REFERENCES business_objects(id) ON DELETE CASCADE,
  source_field_id UUID REFERENCES business_object_fields(id) ON DELETE CASCADE,
  target_field_id UUID REFERENCES business_object_fields(id) ON DELETE SET NULL,
  relation_type TEXT NOT NULL CHECK (relation_type IN ('many_to_one','one_to_many','many_to_many')),
  label TEXT, inverse_label TEXT, metadata JSONB NOT NULL DEFAULT '{}',
  created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  UNIQUE (business_id, source_object_id, target_object_id, source_field_id)
);
CREATE TABLE IF NOT EXISTS business_object_views (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id UUID NOT NULL REFERENCES businesses(id) ON DELETE CASCADE,
  business_object_id UUID NOT NULL REFERENCES business_objects(id) ON DELETE CASCADE,
  owner_user_id UUID REFERENCES auth.users(id) ON DELETE CASCADE,
  name TEXT NOT NULL, view_type TEXT NOT NULL DEFAULT 'table' CHECK (view_type IN ('table','kanban','calendar','list')),
  columns JSONB NOT NULL DEFAULT '[]', filters JSONB NOT NULL DEFAULT '[]',
  sorts JSONB NOT NULL DEFAULT '[]', group_by JSONB, is_shared BOOLEAN NOT NULL DEFAULT FALSE,
  is_default BOOLEAN NOT NULL DEFAULT FALSE, position INTEGER NOT NULL DEFAULT 0,
  metadata JSONB NOT NULL DEFAULT '{}', created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);
CREATE INDEX IF NOT EXISTS idx_business_objects_business ON business_objects(business_id);
CREATE INDEX IF NOT EXISTS idx_business_object_fields_object ON business_object_fields(business_object_id);
CREATE INDEX IF NOT EXISTS idx_business_object_relations_source ON business_object_relations(source_object_id);
CREATE INDEX IF NOT EXISTS idx_business_object_relations_target ON business_object_relations(target_object_id);
CREATE INDEX IF NOT EXISTS idx_business_object_views_object ON business_object_views(business_id, business_object_id);
ALTER TABLE business_objects ENABLE ROW LEVEL SECURITY;
ALTER TABLE business_object_fields ENABLE ROW LEVEL SECURITY;
ALTER TABLE business_object_relations ENABLE ROW LEVEL SECURITY;
ALTER TABLE business_object_views ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Business staff can view object metadata" ON business_objects;
CREATE POLICY "Business staff can view object metadata" ON business_objects FOR SELECT USING (business_id IN (SELECT business_id FROM staff WHERE user_id = auth.uid()));
DROP POLICY IF EXISTS "Business admins can manage object metadata" ON business_objects;
CREATE POLICY "Business admins can manage object metadata" ON business_objects FOR ALL USING (business_id IN (SELECT business_id FROM staff WHERE user_id = auth.uid() AND role IN ('owner','admin'))) WITH CHECK (business_id IN (SELECT business_id FROM staff WHERE user_id = auth.uid() AND role IN ('owner','admin')));
DROP POLICY IF EXISTS "Business staff can view object fields" ON business_object_fields;
CREATE POLICY "Business staff can view object fields" ON business_object_fields FOR SELECT USING (business_object_id IN (SELECT id FROM business_objects WHERE business_id IN (SELECT business_id FROM staff WHERE user_id = auth.uid())));
DROP POLICY IF EXISTS "Business admins can manage object fields" ON business_object_fields;
CREATE POLICY "Business admins can manage object fields" ON business_object_fields FOR ALL USING (business_object_id IN (SELECT id FROM business_objects WHERE business_id IN (SELECT business_id FROM staff WHERE user_id = auth.uid() AND role IN ('owner','admin')))) WITH CHECK (business_object_id IN (SELECT id FROM business_objects WHERE business_id IN (SELECT business_id FROM staff WHERE user_id = auth.uid() AND role IN ('owner','admin'))));
DROP POLICY IF EXISTS "Business staff can view object relations" ON business_object_relations;
CREATE POLICY "Business staff can view object relations" ON business_object_relations FOR SELECT USING (business_id IN (SELECT business_id FROM staff WHERE user_id = auth.uid()));
DROP POLICY IF EXISTS "Business admins can manage object relations" ON business_object_relations;
CREATE POLICY "Business admins can manage object relations" ON business_object_relations FOR ALL USING (business_id IN (SELECT business_id FROM staff WHERE user_id = auth.uid() AND role IN ('owner','admin'))) WITH CHECK (business_id IN (SELECT business_id FROM staff WHERE user_id = auth.uid() AND role IN ('owner','admin')));
DROP POLICY IF EXISTS "Users can view permitted object views" ON business_object_views;
CREATE POLICY "Users can view permitted object views" ON business_object_views FOR SELECT USING (business_id IN (SELECT business_id FROM staff WHERE user_id = auth.uid()) AND (owner_user_id = auth.uid() OR is_shared = TRUE));
DROP POLICY IF EXISTS "Users can manage own object views" ON business_object_views;
CREATE POLICY "Users can manage own object views" ON business_object_views FOR ALL USING (business_id IN (SELECT business_id FROM staff WHERE user_id = auth.uid()) AND owner_user_id = auth.uid()) WITH CHECK (business_id IN (SELECT business_id FROM staff WHERE user_id = auth.uid()) AND owner_user_id = auth.uid());

-- Register the first Avenize business objects against existing authoritative domain tables.
INSERT INTO business_objects (business_id,key,label,plural_label,source_table,open_record_in,is_system)
SELECT b.id,x.key,x.label,x.plural_label,x.source_table,x.open_record_in,true
FROM businesses b CROSS JOIN (VALUES
 ('contact','Contact','Contacts','contacts','side_panel'),
 ('lead','Lead','Leads','leads','side_panel'),
 ('deal','Deal','Deals','deals','record_page'),
 ('task','Task','Tasks','tasks','side_panel'),
 ('invoice','Invoice','Invoices','invoices','record_page'),
 ('payment','Payment','Payments','payments','record_page'),
 ('person','Person','People','staff','side_panel'),
 ('product','Product','Products','products','side_panel'),
 ('project','Project','Projects','projects','record_page')
) AS x(key,label,plural_label,source_table,open_record_in)
ON CONFLICT (business_id,key) DO UPDATE SET label=EXCLUDED.label, plural_label=EXCLUDED.plural_label, source_table=EXCLUDED.source_table, open_record_in=EXCLUDED.open_record_in, updated_at=NOW();
