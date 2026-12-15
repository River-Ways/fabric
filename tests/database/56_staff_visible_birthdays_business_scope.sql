-- Birthday projections must not return data for a group-only or
-- multi-business caller unless the caller names a directly staffed business.
DO $contract$
DECLARE
  v_scoped text;
  v_legacy text;
BEGIN
  IF to_regprocedure('public.staff_visible_birthdays(uuid)') IS NULL
     OR to_regprocedure('public.staff_visible_birthdays()') IS NULL THEN
    RAISE EXCEPTION 'TEST FAIL: birthday projection signatures are missing';
  END IF;

  SELECT pg_get_functiondef('public.staff_visible_birthdays(uuid)'::regprocedure)
    INTO v_scoped;
  SELECT pg_get_functiondef('public.staff_visible_birthdays()'::regprocedure)
    INTO v_legacy;

  IF position('AUTH.UID()' IN upper(v_scoped)) = 0
     OR position('P_BUSINESS_ID' IN upper(v_scoped)) = 0
     OR position('V_MEMBERSHIP_COUNT <> 1' IN upper(v_scoped)) = 0
     OR position('COUNT(*)' IN upper(v_legacy)) = 0 THEN
    RAISE EXCEPTION 'TEST FAIL: birthday projection lacks selected-business direct membership checks';
  END IF;

  IF has_function_privilege('anon', 'public.staff_visible_birthdays(uuid)', 'EXECUTE') THEN
    RAISE EXCEPTION 'TEST FAIL: anonymous role can execute selected-business birthday projection';
  END IF;
END
$contract$;

BEGIN;
SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub', 'e9000000-0000-9000-8000-000000000001', true);
DO $runtime$
BEGIN
  IF EXISTS (SELECT 1 FROM public.staff_visible_birthdays('e9000000-0000-9000-8000-000000000002'::uuid)) THEN
    RAISE EXCEPTION 'TEST FAIL: birthday projection exposed a business without direct staff membership';
  END IF;
  IF EXISTS (SELECT 1 FROM public.staff_visible_birthdays()) THEN
    RAISE EXCEPTION 'TEST FAIL: legacy birthday projection exposed data without exactly one staff identity';
  END IF;
END
$runtime$;
ROLLBACK;

DO $done$
BEGIN
  RAISE NOTICE 'PASS: birthday projections are scoped to a unique direct staff membership';
END
$done$;
