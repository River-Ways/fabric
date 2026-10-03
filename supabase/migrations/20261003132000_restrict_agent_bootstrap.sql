-- Harden the bootstrap function so registry writes require an owner/admin/manager.
CREATE OR REPLACE FUNCTION public.bootstrap_default_ai_agents(p_business_id UUID)
RETURNS INTEGER LANGUAGE plpgsql SECURITY INVOKER SET search_path = public AS $$
DECLARE v_count INTEGER;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM get_current_staff() WHERE business_id = p_business_id AND role IN ('owner','admin','manager')) THEN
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
