-- Feature-interest authorization and business attribution.
-- The active business is a client-side choice, so the client states it and the
-- server verifies it. Omitting it is only unambiguous for a single-business
-- member: picking the earliest staff row would file interest against whichever
-- business the person joined first.

BEGIN;

DO $fixture$
DECLARE
  trigger_row record;
BEGIN
  FOR trigger_row IN
    SELECT t.tgname
    FROM pg_trigger t
    JOIN pg_class c ON c.oid = t.tgrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public'
      AND c.relname = 'businesses'
      AND NOT t.tgisinternal
      AND t.tgname LIKE 'on_business_created%'
  LOOP
    EXECUTE format('ALTER TABLE public.businesses DISABLE TRIGGER %I', trigger_row.tgname);
  END LOOP;

  INSERT INTO public.organizations (id, name)
  VALUES ('f5000000-0000-4000-8000-000000000001', 'Feature Interest Org')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO public.businesses (id, name, organization_id)
  VALUES
    ('f5000000-0000-4000-8000-000000000002', 'Interest A', 'f5000000-0000-4000-8000-000000000001'),
    ('f5000000-0000-4000-8000-000000000003', 'Interest B', 'f5000000-0000-4000-8000-000000000001'),
    ('f5000000-0000-4000-8000-000000000004', 'Interest Foreign', 'f5000000-0000-4000-8000-000000000001')
  ON CONFLICT (id) DO NOTHING;

  INSERT INTO auth.users (id, email) VALUES
    ('f5000000-0000-4000-8000-000000000005', 'interest-solo@probe.test'),
    ('f5000000-0000-4000-8000-000000000006', 'interest-multi@probe.test'),
    ('f5000000-0000-4000-8000-000000000007', 'interest-peer@probe.test'),
    ('f5000000-0000-4000-8000-000000000008', 'interest-orphan@probe.test'),
    ('f5000000-0000-4000-8000-000000000009', 'interest-foreign@probe.test')
  ON CONFLICT (id) DO NOTHING;

  -- The multi-business member joined A first, so LIMIT 1 would pick A.
  INSERT INTO public.staff (business_id, user_id, name, email, role, created_at) VALUES
    ('f5000000-0000-4000-8000-000000000002', 'f5000000-0000-4000-8000-000000000005', 'Solo Owner', 'interest-solo@probe.test', 'owner', '2026-01-01'),
    ('f5000000-0000-4000-8000-000000000002', 'f5000000-0000-4000-8000-000000000006', 'Multi A', 'interest-multi@probe.test', 'owner', '2026-01-01'),
    ('f5000000-0000-4000-8000-000000000003', 'f5000000-0000-4000-8000-000000000006', 'Multi B', 'interest-multi@probe.test', 'owner', '2026-02-01'),
    ('f5000000-0000-4000-8000-000000000002', 'f5000000-0000-4000-8000-000000000007', 'Peer A', 'interest-peer@probe.test', 'staff', '2026-01-01'),
    ('f5000000-0000-4000-8000-000000000004', 'f5000000-0000-4000-8000-000000000009', 'Foreign Owner', 'interest-foreign@probe.test', 'owner', '2026-01-01');
END
$fixture$;

-- 1. A single-business member may omit the business; it resolves to theirs.
SET LOCAL role authenticated;
SELECT set_config('request.jwt.claims', '{"sub":"f5000000-0000-4000-8000-000000000005"}', true);

DO $test$
DECLARE
  v jsonb;
  v_count int;
  v_failed boolean;
BEGIN
  v := public.register_feature_interest('business-graph', 'solo');
  IF (v->>'business_id') <> 'f5000000-0000-4000-8000-000000000002' THEN
    RAISE EXCEPTION 'FAIL single member omission resolved to %', v->>'business_id';
  END IF;
  RAISE NOTICE 'PASS single-business member may omit the business';

  v := public.register_feature_interest('business-graph', 'solo updated');
  SELECT count(*) INTO v_count FROM public.my_feature_interest();
  IF v_count <> 1 THEN
    RAISE EXCEPTION 'FAIL repeat registration produced % rows', v_count;
  END IF;
  RAISE NOTICE 'PASS registration is idempotent and keeps one row';

  BEGIN
    PERFORM public.register_feature_interest('   ', null);
    RAISE EXCEPTION 'FAIL blank key accepted';
  EXCEPTION WHEN sqlstate '22023' THEN
    NULL;
  END;
  BEGIN
    PERFORM public.register_feature_interest(repeat('x', 121), null);
    RAISE EXCEPTION 'FAIL over-long key accepted';
  EXCEPTION WHEN sqlstate '22023' THEN
    NULL;
  END;
  BEGIN
    PERFORM public.register_feature_interest('crm', repeat('n', 1001));
    RAISE EXCEPTION 'FAIL over-long note accepted';
  EXCEPTION WHEN sqlstate '22023' THEN
    NULL;
  END;
  RAISE NOTICE 'PASS blank and over-long inputs are rejected';
END
$test$;

-- 2. A multi-business member must state which business.
SELECT set_config('request.jwt.claims', '{"sub":"f5000000-0000-4000-8000-000000000006"}', true);

DO $test$
DECLARE
  v jsonb;
  v_rows int;
  v_failed boolean := false;
BEGIN
  BEGIN
    PERFORM public.register_feature_interest('crm');
    v_failed := true;
  EXCEPTION WHEN sqlstate '22023' THEN
    NULL;
  END;
  IF v_failed THEN
    RAISE EXCEPTION 'FAIL multi-business member registered without a business';
  END IF;
  RAISE NOTICE 'PASS multi-business member cannot omit the business';

  SELECT count(*) INTO v_rows FROM public.feature_interest
   WHERE user_id = 'f5000000-0000-4000-8000-000000000006';
  IF v_rows <> 0 THEN
    RAISE EXCEPTION 'FAIL ambiguous registration wrote % rows', v_rows;
  END IF;

  BEGIN
    PERFORM public.my_feature_interest();
    v_failed := true;
  EXCEPTION WHEN sqlstate '22023' THEN
    NULL;
  END;
  IF v_failed THEN
    RAISE EXCEPTION 'FAIL multi-business read without a business returned rows';
  END IF;
  RAISE NOTICE 'PASS multi-business read requires the business too';

  v := public.register_feature_interest('crm', 'chosen B', 'f5000000-0000-4000-8000-000000000003');
  IF (v->>'business_id') <> 'f5000000-0000-4000-8000-000000000003' THEN
    RAISE EXCEPTION 'FAIL explicit business ignored';
  END IF;
  SELECT count(*) INTO v_rows FROM public.my_feature_interest('f5000000-0000-4000-8000-000000000003');
  IF v_rows <> 1 THEN
    RAISE EXCEPTION 'FAIL explicit business read returned % rows', v_rows;
  END IF;
  SELECT count(*) INTO v_rows FROM public.my_feature_interest('f5000000-0000-4000-8000-000000000002');
  IF v_rows <> 0 THEN
    RAISE EXCEPTION 'FAIL interest leaked into the other business (% rows)', v_rows;
  END IF;
  RAISE NOTICE 'PASS explicit business is honoured and scoped';
END
$test$;

-- 3. A non-member business is refused, and nothing is written.
DO $test$
DECLARE
  v_rows int;
BEGIN
  BEGIN
    PERFORM public.register_feature_interest('crm', null, 'f5000000-0000-4000-8000-000000000004');
    RAISE EXCEPTION 'FAIL non-member business accepted';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
  SELECT count(*) INTO v_rows FROM public.feature_interest
   WHERE business_id = 'f5000000-0000-4000-8000-000000000004';
  IF v_rows <> 0 THEN
    RAISE EXCEPTION 'FAIL non-member write landed';
  END IF;
  RAISE NOTICE 'PASS non-member business is refused without a write';
END
$test$;

-- 4. A peer in the same business cannot read someone else's interest.
SELECT set_config('request.jwt.claims', '{"sub":"f5000000-0000-4000-8000-000000000007"}', true);
DO $test$
DECLARE
  v_rows int;
BEGIN
  SELECT count(*) INTO v_rows FROM public.my_feature_interest('f5000000-0000-4000-8000-000000000002');
  IF v_rows <> 0 THEN
    RAISE EXCEPTION 'FAIL peer saw % rows', v_rows;
  END IF;
  RAISE NOTICE 'PASS interest is per person, not per business';
END
$test$;

-- 5. A user with no staff row cannot register.
SELECT set_config('request.jwt.claims', '{"sub":"f5000000-0000-4000-8000-000000000008"}', true);
DO $test$
BEGIN
  BEGIN
    PERFORM public.register_feature_interest('crm');
    RAISE EXCEPTION 'FAIL membership-free user registered';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
  RAISE NOTICE 'PASS a user without membership is refused';
END
$test$;

-- 6. The table itself is not writable, even if a grant is restored.
GRANT INSERT ON public.feature_interest TO authenticated;
DO $test$
BEGIN
  BEGIN
    INSERT INTO public.feature_interest (business_id, user_id, feature_key)
    VALUES ('f5000000-0000-4000-8000-000000000002', auth.uid(), 'crm');
    RAISE EXCEPTION 'FAIL direct insert accepted';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
  RAISE NOTICE 'PASS a restored grant still cannot write (no INSERT policy)';
END
$test$;
REVOKE INSERT ON public.feature_interest FROM authenticated;

RESET ROLE;

-- 7. Anonymous callers cannot execute the RPCs.
SET LOCAL role anon;
DO $test$
BEGIN
  BEGIN
    PERFORM public.register_feature_interest('crm');
    RAISE EXCEPTION 'FAIL anon executed register_feature_interest';
  EXCEPTION WHEN insufficient_privilege THEN
    NULL;
  END;
  RAISE NOTICE 'PASS anonymous callers are refused';
END
$test$;

RESET ROLE;
ROLLBACK;
