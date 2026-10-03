-- 20261003130000_governed_ai_agent_registry.sql
-- Governed tenant-scoped agent registry. Avenize authorization remains authoritative.

CREATE TABLE IF NOT EXISTS public.ai_agent_definitions (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  business_id UUID NOT NULL REFERENCES public.businesses(id) ON DELETE CASCADE,
  agent_key TEXT NOT NULL,
  display_name TEXT NOT NULL,
  role TEXT NOT NULL,
  owner TEXT NOT NULL,
  skills JSONB NOT NULL DEFAULT '[]'::jsonb,
  allowed_tools JSONB NOT NULL DEFAULT '[]'::jsonb,
  business_scopes JSONB NOT NULL DEFAULT '[]'::jsonb,
  approval_policy JSONB NOT NULL DEFAULT '{}'::jsonb,
  evidence_policy JSONB NOT NULL DEFAULT '{}'::jsonb,
  outcome_policy JSONB NOT NULL DEFAULT '{}'::jsonb,
  status TEXT NOT NULL DEFAULT 'configured' CHECK (status IN ('configured','active','paused','retired')),
  version INTEGER NOT NULL DEFAULT 1,
  created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
  UNIQUE (business_id, agent_key, version)
);

CREATE INDEX IF NOT EXISTS ai_agent_definitions_business_idx
  ON public.ai_agent_definitions(business_id, status);

ALTER TABLE public.ai_agent_definitions ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS ai_agent_definitions_select ON public.ai_agent_definitions;
CREATE POLICY ai_agent_definitions_select ON public.ai_agent_definitions
  FOR SELECT TO authenticated
  USING (business_id IN (SELECT business_id FROM get_current_staff()));

DROP POLICY IF EXISTS ai_agent_definitions_insert ON public.ai_agent_definitions;
CREATE POLICY ai_agent_definitions_insert ON public.ai_agent_definitions
  FOR INSERT TO authenticated
  WITH CHECK (business_id IN (SELECT business_id FROM get_current_staff() WHERE role IN ('owner','admin','manager')));

DROP POLICY IF EXISTS ai_agent_definitions_update ON public.ai_agent_definitions;
CREATE POLICY ai_agent_definitions_update ON public.ai_agent_definitions
  FOR UPDATE TO authenticated
  USING (business_id IN (SELECT business_id FROM get_current_staff() WHERE role IN ('owner','admin','manager')))
  WITH CHECK (business_id IN (SELECT business_id FROM get_current_staff() WHERE role IN ('owner','admin','manager')));

CREATE OR REPLACE FUNCTION public.bootstrap_default_ai_agents(p_business_id UUID)
RETURNS INTEGER LANGUAGE plpgsql SECURITY INVOKER AS $$
DECLARE v_count INTEGER;
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM get_current_staff()
    WHERE business_id = p_business_id AND role IN ('owner','admin','manager')
  ) THEN
    RAISE EXCEPTION 'agent registry management requires owner, admin, or manager access';
  END IF;
  INSERT INTO public.ai_agent_definitions
    (business_id, agent_key, display_name, role, owner, skills, allowed_tools, business_scopes, approval_policy, evidence_policy, outcome_policy, status)
  VALUES
    (p_business_id,'sarah','Sarah','Business orchestrator','sarah','["business-map","business-memory","intent","evidence"]','["authorized-read","approved-actions"]','["authorized-business-context"]','{"consequential_actions":"human_approval"}','{"material_claims":"source_required","unknown":"report_unknown"}','{"record_business_event":true,"capture_outcome":true}','active'),
    (p_business_id,'growth','Growth','Growth intelligence','growth','["seo","growth-intelligence","business-memory"]','["authorized-analytics","approved-external-connectors"]','["marketing","growth","authorized-business-context"]','{"campaign_changes":"human_approval"}','{"metrics":"source_required","external_data":"attributed"}','{"record_business_event":true,"capture_outcome":true}','configured'),
    (p_business_id,'finance','Finance','Finance operator','finance','["finance-analysis","business-memory"]','["authorized-finance-read","approved-finance-actions"]','["finance","authorized-business-context"]','{"financial_actions":"explicit_approval"}','{"financial_claims":"ledger_or_source_required"}','{"record_business_event":true,"capture_outcome":true}','configured'),
    (p_business_id,'operations','Operations','Operations operator','operations','["projects","process","meetings","business-map"]','["authorized-operations-read","approved-actions"]','["projects","operations","meetings"]','{"externally_consequential":"human_approval"}','{"operational_claims":"record_required"}','{"record_business_event":true,"capture_outcome":true}','configured'),
    (p_business_id,'people','People','People operator','people','["hr","organization","business-memory"]','["authorized-people-read","approved-people-actions"]','["people","organization"]','{"access_or_people_changes":"human_approval"}','{"people_claims":"authorized_record_required"}','{"record_business_event":true,"capture_outcome":true}','configured'),
    (p_business_id,'engineering','Engineering','Engineering operator','engineering','["quality","security","deployment","governance"]','["repository-read","approved-deployment-actions"]','["platform","engineering"]','{"deployment_or_security_changes":"human_approval"}','{"technical_claims":"repository_or_runtime_evidence"}','{"record_business_event":true,"capture_outcome":true}','configured')
  ON CONFLICT (business_id, agent_key, version) DO NOTHING;
  GET DIAGNOSTICS v_count = ROW_COUNT;
  RETURN v_count;
END; $$;

REVOKE ALL ON FUNCTION public.bootstrap_default_ai_agents(UUID) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.bootstrap_default_ai_agents(UUID) TO authenticated;

COMMENT ON TABLE public.ai_agent_definitions IS 'Tenant-scoped governed agent registry. Agents orchestrate bounded skills/tools; Avenize authorization remains authoritative.';
