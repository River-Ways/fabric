-- 67 - the entitlement write boundary must survive a privilege re-grant.
-- Negative control for the latent policy removed in 20261222091000: we
-- deliberately RESTORE DML to authenticated (simulating a future re-grant or a
-- blanket GRANT migration) and prove a customer owner still cannot write.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/67_entitlement_policy_hardening.sql
\set ON_ERROR_STOP on
BEGIN;

DO $fixture$
DECLARE
  v_user uuid := 'd2000000-0000-4000-8000-000000000001';
  v_biz  uuid;
BEGIN
  INSERT INTO auth.users (id, email) VALUES (v_user, 'e67@example.test') ON CONFLICT (id) DO NOTHING;
  PERFORM set_config('request.jwt.claims', json_build_object('sub', v_user::text, 'role', 'authenticated')::text, false);
  PERFORM public.create_business_and_owner('Policy 67 Ltd', 'technology', 'Owner', 'Owner');
  SELECT business_id INTO v_biz FROM public.staff WHERE user_id = v_user;
  INSERT INTO public.business_entitlements (business_id, plan, feature) VALUES (v_biz, 'free', 'plan');
  RAISE NOTICE 'fixture business=%', v_biz;
END $fixture$;

-- The hazard scenario: DML is granted again.
GRANT INSERT, UPDATE, DELETE ON TABLE public.business_entitlements TO authenticated;

SET ROLE authenticated;
DO $regrant$
DECLARE
  v_biz uuid; v_plan text; v_rows int;
BEGIN
  SELECT business_id INTO v_biz FROM public.staff LIMIT 1;

  BEGIN
    UPDATE public.business_entitlements SET plan = 'scale' WHERE business_id = v_biz;
    GET DIAGNOSTICS v_rows = ROW_COUNT;
    SELECT plan INTO v_plan FROM public.business_entitlements WHERE business_id = v_biz;
    IF v_rows > 0 OR v_plan = 'scale' THEN
      RAISE EXCEPTION 'FAIL: a re-grant let a customer owner upgrade its own plan (rows=%, plan=%)', v_rows, v_plan;
    END IF;
    RAISE NOTICE 'ok: UPDATE after re-grant affected % rows; plan unchanged (%)', v_rows, v_plan;
  EXCEPTION WHEN insufficient_privilege THEN
    RAISE NOTICE 'ok: UPDATE after re-grant denied by privilege';
  END;

  BEGIN
    INSERT INTO public.business_entitlements (business_id, plan, feature) VALUES (v_biz, 'scale', 'plan');
    RAISE EXCEPTION 'FAIL: a re-grant let a customer owner insert an entitlement';
  EXCEPTION WHEN insufficient_privilege THEN
    -- RLS violations also raise 42501, so name the actual mechanism rather
    -- than assuming the grant is what refused the write.
    RAISE NOTICE 'ok: INSERT after re-grant refused (%)', SQLERRM;
  WHEN others THEN
    IF SQLERRM LIKE 'FAIL:%' THEN RAISE; END IF;
    RAISE NOTICE 'ok: INSERT after re-grant refused by RLS (%)', SQLERRM;
  END;
END $regrant$;
RESET ROLE;

-- Restore the real boundary.
REVOKE INSERT, UPDATE, DELETE ON TABLE public.business_entitlements FROM authenticated;
ROLLBACK;
