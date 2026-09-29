-- Discovery observation write contract: one membership-guarded write path for B7/B8 ingestion.
-- Observations remain timestamped FACTs; this RPC centralizes tenant/target/observer validation.

CREATE OR REPLACE FUNCTION public.record_discovery_observation(
  p_business_id UUID,
  p_target_id UUID,
  p_engine TEXT,
  p_avenize_present BOOLEAN,
  p_avenize_cited BOOLEAN DEFAULT false,
  p_citation_url TEXT DEFAULT NULL,
  p_position INT DEFAULT NULL,
  p_competitors JSONB DEFAULT '[]'::jsonb,
  p_ai_statement TEXT DEFAULT NULL,
  p_notes TEXT DEFAULT NULL,
  p_observed_by UUID DEFAULT NULL,
  p_observed_at TIMESTAMPTZ DEFAULT NOW()
)
RETURNS UUID
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE v_id UUID;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.get_current_staff() cs WHERE cs.business_id = p_business_id) THEN
    RAISE EXCEPTION 'not authorized for business';
  END IF;
  IF NOT EXISTS (
    SELECT 1 FROM public.discovery_targets t
    WHERE t.id = p_target_id AND t.business_id = p_business_id AND t.active
  ) THEN
    RAISE EXCEPTION 'invalid discovery target';
  END IF;
  IF p_observed_by IS NOT NULL AND NOT EXISTS (
    SELECT 1 FROM public.staff s WHERE s.id = p_observed_by AND s.business_id = p_business_id
  ) THEN
    RAISE EXCEPTION 'invalid observer';
  END IF;
  IF p_engine NOT IN ('google','bing','chatgpt','perplexity','claude','gemini','other') THEN
    RAISE EXCEPTION 'invalid discovery engine';
  END IF;

  INSERT INTO public.discovery_observations (
    business_id, target_id, engine, avenize_present, avenize_cited,
    citation_url, position, competitors, ai_statement, notes, observed_by, observed_at
  ) VALUES (
    p_business_id, p_target_id, p_engine, p_avenize_present, p_avenize_cited,
    NULLIF(trim(p_citation_url), ''), p_position, COALESCE(p_competitors, '[]'::jsonb),
    NULLIF(trim(p_ai_statement), ''), NULLIF(trim(p_notes), ''),
    p_observed_by, COALESCE(p_observed_at, NOW())
  )
  RETURNING id INTO v_id;
  RETURN v_id;
END;
$$;

REVOKE ALL ON FUNCTION public.record_discovery_observation(
  UUID, UUID, TEXT, BOOLEAN, BOOLEAN, TEXT, INT, JSONB, TEXT, TEXT, UUID, TIMESTAMPTZ
) FROM PUBLIC;

GRANT EXECUTE ON FUNCTION public.record_discovery_observation(
  UUID, UUID, TEXT, BOOLEAN, BOOLEAN, TEXT, INT, JSONB, TEXT, TEXT, UUID, TIMESTAMPTZ
) TO authenticated;
