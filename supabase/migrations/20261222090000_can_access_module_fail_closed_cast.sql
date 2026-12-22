-- 2026-12-22: the unknown-module branch returned untyped NULLs, which PL/pgSQL resolves to
-- text and then rejects against the INTEGER output columns:
--   ERROR: structure of query does not match function result type
-- So the documented fail-closed path raised instead of returning a denial.
-- Cast the NULLs, and assert the branch on creation so it cannot regress.
CREATE OR REPLACE FUNCTION public.can_access_module(
  p_business_id UUID,
  p_module_key TEXT
)
RETURNS TABLE(can_access BOOLEAN, entitled BOOLEAN, ready BOOLEAN, min_tier INTEGER, current_tier INTEGER) AS $$
DECLARE
  v_min_tier INTEGER;
  v_ready BOOLEAN;
  v_current_tier INTEGER;
BEGIN
  SELECT m.min_plan_tier INTO v_min_tier FROM public.module_plan_tiers m WHERE m.module_key = p_module_key;
  IF v_min_tier IS NULL THEN
    RETURN QUERY SELECT false, false, false, NULL::INTEGER, NULL::INTEGER;
    RETURN;
  END IF;

  SELECT COALESCE(s.ready, false) INTO v_ready FROM public.module_status s WHERE s.module_key = p_module_key;
  v_current_tier := public.resolve_plan_tier(p_business_id);

  RETURN QUERY SELECT
    (v_current_tier >= v_min_tier) AND v_ready,
    (v_current_tier >= v_min_tier),
    v_ready,
    v_min_tier,
    v_current_tier;
END;
$$ LANGUAGE plpgsql STABLE;

DO $verify$
DECLARE v record;
BEGIN
  SELECT * INTO v FROM public.can_access_module(gen_random_uuid(), 'definitely_not_a_module');
  IF v.can_access OR v.entitled OR v.ready OR v.min_tier IS NOT NULL THEN
    RAISE EXCEPTION 'unknown-module branch is not fail-closed';
  END IF;
  RAISE NOTICE 'ok: unknown-module branch returns a denial instead of raising';
END $verify$;
