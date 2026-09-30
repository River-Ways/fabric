-- 20260930160000_ai_capability_memory_and_skills.sql
-- Native capability layer inspired by open-source agent, memory and skills patterns.
-- Avenize remains authoritative for tenant isolation, authorization and business state.

CREATE TABLE IF NOT EXISTS public.ai_memory_entries (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  subject_type TEXT NOT NULL, subject_id UUID, predicate TEXT NOT NULL,
  object_text TEXT, object_id UUID, source_type TEXT NOT NULL, source_id UUID,
  confidence NUMERIC(5,4) NOT NULL DEFAULT 1 CHECK (confidence >= 0 AND confidence <= 1),
  valid_from TIMESTAMPTZ, valid_to TIMESTAMPTZ,
  metadata JSONB NOT NULL DEFAULT '{}'::jsonb, deleted_at TIMESTAMPTZ,
  created_by UUID, created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  CHECK (object_text IS NOT NULL OR object_id IS NOT NULL)
);

CREATE INDEX IF NOT EXISTS ai_memory_entries_business_idx
  ON public.ai_memory_entries(business_id, created_at DESC);
CREATE INDEX IF NOT EXISTS ai_memory_entries_subject_idx
  ON public.ai_memory_entries(business_id, subject_type, subject_id);
CREATE INDEX IF NOT EXISTS ai_memory_entries_predicate_idx
  ON public.ai_memory_entries(business_id, predicate);

ALTER TABLE public.ai_memory_entries ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS ai_memory_entries_select ON public.ai_memory_entries;
CREATE POLICY ai_memory_entries_select ON public.ai_memory_entries
  FOR SELECT TO authenticated
  USING (business_id IN (SELECT business_id FROM get_current_staff()));
DROP POLICY IF EXISTS ai_memory_entries_insert ON public.ai_memory_entries;
CREATE POLICY ai_memory_entries_insert ON public.ai_memory_entries
  FOR INSERT TO authenticated
  WITH CHECK (business_id IN (SELECT business_id FROM get_current_staff()));
DROP POLICY IF EXISTS ai_memory_entries_update ON public.ai_memory_entries;
CREATE POLICY ai_memory_entries_update ON public.ai_memory_entries
  FOR UPDATE TO authenticated
  USING (business_id IN (SELECT business_id FROM get_current_staff()))
  WITH CHECK (business_id IN (SELECT business_id FROM get_current_staff()));

CREATE TABLE IF NOT EXISTS public.ai_skill_definitions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  slug TEXT NOT NULL, name TEXT NOT NULL, description TEXT NOT NULL, objective TEXT NOT NULL,
  input_schema JSONB NOT NULL DEFAULT '{}'::jsonb,
  output_schema JSONB NOT NULL DEFAULT '{}'::jsonb,
  allowed_tools JSONB NOT NULL DEFAULT '[]'::jsonb,
  risk_class TEXT NOT NULL DEFAULT 'low' CHECK (risk_class IN ('low','medium','high','critical')),
  verification_rule TEXT NOT NULL, approval_required BOOLEAN NOT NULL DEFAULT FALSE,
  is_active BOOLEAN NOT NULL DEFAULT TRUE, version INTEGER NOT NULL DEFAULT 1,
  created_by UUID, created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (business_id, slug, version)
);

CREATE INDEX IF NOT EXISTS ai_skill_definitions_business_idx
  ON public.ai_skill_definitions(business_id, is_active);
ALTER TABLE public.ai_skill_definitions ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS ai_skill_definitions_select ON public.ai_skill_definitions;
CREATE POLICY ai_skill_definitions_select ON public.ai_skill_definitions
  FOR SELECT TO authenticated
  USING (business_id IN (SELECT business_id FROM get_current_staff()));
DROP POLICY IF EXISTS ai_skill_definitions_insert ON public.ai_skill_definitions;
CREATE POLICY ai_skill_definitions_insert ON public.ai_skill_definitions
  FOR INSERT TO authenticated
  WITH CHECK (business_id IN (SELECT business_id FROM get_current_staff() WHERE role IN ('owner','admin','manager')));
DROP POLICY IF EXISTS ai_skill_definitions_update ON public.ai_skill_definitions;
CREATE POLICY ai_skill_definitions_update ON public.ai_skill_definitions
  FOR UPDATE TO authenticated
  USING (business_id IN (SELECT business_id FROM get_current_staff() WHERE role IN ('owner','admin','manager')))
  WITH CHECK (business_id IN (SELECT business_id FROM get_current_staff() WHERE role IN ('owner','admin','manager')));

CREATE OR REPLACE FUNCTION public.record_ai_memory(
  p_business_id UUID, p_subject_type TEXT, p_subject_id UUID, p_predicate TEXT,
  p_object_text TEXT, p_object_id UUID, p_source_type TEXT, p_source_id UUID,
  p_confidence NUMERIC DEFAULT 1, p_valid_from TIMESTAMPTZ DEFAULT NULL,
  p_valid_to TIMESTAMPTZ DEFAULT NULL, p_metadata JSONB DEFAULT '{}'::jsonb
) RETURNS UUID LANGUAGE plpgsql SECURITY INVOKER AS $$
DECLARE v_id UUID;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM get_current_staff() WHERE business_id = p_business_id)
  THEN RAISE EXCEPTION 'business access denied'; END IF;
  INSERT INTO public.ai_memory_entries (
    business_id, subject_type, subject_id, predicate, object_text, object_id,
    source_type, source_id, confidence, valid_from, valid_to, metadata, created_by
  ) VALUES (
    p_business_id, p_subject_type, p_subject_id, p_predicate, p_object_text, p_object_id,
    p_source_type, p_source_id, LEAST(GREATEST(p_confidence,0),1),
    p_valid_from, p_valid_to, COALESCE(p_metadata,'{}'::jsonb), auth.uid()
  ) RETURNING id INTO v_id;
  RETURN v_id;
END; $$;

REVOKE ALL ON FUNCTION public.record_ai_memory(
  UUID,TEXT,UUID,TEXT,TEXT,UUID,TEXT,UUID,NUMERIC,TIMESTAMPTZ,TIMESTAMPTZ,JSONB
) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.record_ai_memory(
  UUID,TEXT,UUID,TEXT,TEXT,UUID,TEXT,UUID,NUMERIC,TIMESTAMPTZ,TIMESTAMPTZ,JSONB
) TO authenticated;

COMMENT ON TABLE public.ai_memory_entries IS
  'Tenant-scoped, source-attributed business memory/relationship facts. Never overrides authoritative records.';
COMMENT ON TABLE public.ai_skill_definitions IS
  'Tenant-scoped bounded AI skills with declared tools, risk and verification contracts.';
