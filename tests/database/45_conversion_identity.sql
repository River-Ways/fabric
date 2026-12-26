-- ============================================
-- Ads Gate F-02 — durable conversion identity (database half)
-- ============================================
-- STATUS: WIRED AND EXECUTED by the clean migration CI job.
-- The migration is part of supabase/migrations/ and the suite runs only after
-- the complete chain has applied. Production ledger application is verified
-- separately; this test is not evidence of a production database change.
--
-- What this suite proves:
--   1. The durable identity is (provider, reference) and the database enforces
--      it — not the browser. This is the mechanism that makes a second tab, a
--      reload with cleared storage, a concurrent request and a duplicate
--      webhook all collapse to one conversion.
--   2. Claiming is idempotent: the second caller is told already_claimed and the
--      original row is untouched (history preserved).
--   3. A rejected claim does not consume the identity: the failed attempt rolls
--      back and a later legitimate retry still wins.
--   4. Provider scoping: the same reference string from two providers is two
--      conversions, not one.
--   5. The table is unreachable from a browser session and the writer RPC is
--      service_role only; the reconciliation read is membership-guarded.
--
-- Negative control: dropping the unique constraint makes GROUP 1 fail; granting
-- EXECUTE on claim_purchase_conversion to authenticated makes GROUP 5 fail.
--
--   psql "$DB_URL" -v ON_ERROR_STOP=1 -f tests/database/45_conversion_identity.sql
-- ============================================

BEGIN;

CREATE SCHEMA IF NOT EXISTS tests;

CREATE OR REPLACE FUNCTION tests.set_user(p_user_uuid uuid)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  -- Mirror the complete PostgREST/Supabase request context. auth.uid() and
  -- get_current_staff() may read the individual compatibility GUCs as well
  -- as the consolidated claims JSON; setting only one representation makes
  -- this test unlike a real authenticated request.
  PERFORM set_config('request.jwt.claims',
    json_build_object('sub', p_user_uuid::text, 'role', 'authenticated')::text, false);
  PERFORM set_config('request.jwt.claim.sub', p_user_uuid::text, false);
  PERFORM set_config('request.jwt.claim.role', 'authenticated', false);
END $$;

CREATE OR REPLACE FUNCTION tests.assert_true(p_cond boolean, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF p_cond IS DISTINCT FROM true THEN
    RAISE EXCEPTION 'TEST FAIL: % -- expected true, got %', p_description, p_cond;
  END IF;
  RAISE NOTICE 'ok: %', p_description;
END $$;

CREATE OR REPLACE FUNCTION tests.assert_eq(p_actual anyelement, p_expected anyelement, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  IF p_actual IS DISTINCT FROM p_expected THEN
    RAISE EXCEPTION 'TEST FAIL: % -- expected %, got %', p_description, p_expected, p_actual;
  END IF;
  RAISE NOTICE 'ok: %', p_description;
END $$;

CREATE OR REPLACE FUNCTION tests.assert_raises(p_stmt text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  BEGIN
    EXECUTE p_stmt;
  EXCEPTION WHEN others THEN
    RAISE NOTICE 'ok (raised: %): %', SQLERRM, p_description;
    RETURN;
  END;
  RAISE EXCEPTION 'TEST FAIL: % -- statement did not raise', p_description;
END $$;

CREATE OR REPLACE FUNCTION tests.assert_call_denied(p_stmt text, p_description text)
RETURNS void LANGUAGE plpgsql AS $$
BEGIN
  BEGIN
    EXECUTE p_stmt;
  EXCEPTION
    WHEN insufficient_privilege THEN
      RAISE NOTICE 'ok (denied): %', p_description;
      RETURN;
  END;
  RAISE EXCEPTION 'TEST FAIL: % -- call was NOT denied', p_description;
END $$;

GRANT USAGE ON SCHEMA tests TO authenticated;
GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA tests TO authenticated;

-- ---------------------------------------------------------------- fixtures
-- A fresh organization + two businesses per run, so the suite is re-runnable.
-- Isolation replaces cleanup: every assertion is scoped to this run's ids.
DO $fixture$
DECLARE
  v_suffix text := substr(replace(gen_random_uuid()::text, '-', ''), 1, 8);
  v_org  uuid := gen_random_uuid();
  v_org_b uuid := gen_random_uuid();
  v_biz  uuid := gen_random_uuid();
  v_biz_b uuid := gen_random_uuid();
  v_owner uuid := gen_random_uuid();
  v_outsider uuid := gen_random_uuid();
BEGIN
  INSERT INTO public.organizations (id, name) VALUES (v_org, 'Org Conv ' || v_suffix), (v_org_b, 'Org Conv B ' || v_suffix);
  INSERT INTO public.businesses (id, name, organization_id)
    VALUES (v_biz, 'Business Conv ' || v_suffix, v_org),
           (v_biz_b, 'Business Conv B ' || v_suffix, v_org_b);
  INSERT INTO auth.users (id, email)
    VALUES (v_owner, 'conv-owner-' || v_suffix || '@fixture.test'),
           (v_outsider, 'conv-out-' || v_suffix || '@fixture.test');
  INSERT INTO public.staff (id, business_id, user_id, name, email, role, member_kind, is_active, active)
    VALUES (gen_random_uuid(), v_biz, v_owner, 'Conv Owner', 'conv-owner-' || v_suffix || '@fixture.test', 'owner', 'owner', true, true),
           (gen_random_uuid(), v_biz_b, v_outsider, 'Conv Outsider', 'conv-out-' || v_suffix || '@fixture.test', 'owner', 'owner', true, true);

  -- Export for the assertions below. Session settings survive inside the
  -- transaction, so the test bodies can read them without temp tables.
  PERFORM set_config('test.conv.biz', v_biz::text, true);
  PERFORM set_config('test.conv.biz_b', v_biz_b::text, true);
  PERFORM set_config('test.conv.owner', v_owner::text, true);
  PERFORM set_config('test.conv.outsider', v_outsider::text, true);
END $fixture$;

-- ---------------------------------------------------------------------------
-- GROUP 1: the durable identity is enforced by the database
-- ---------------------------------------------------------------------------
SELECT tests.assert_true(
  to_regclass('public.conversion_claims') IS NOT NULL,
  'conversion_claims exists');

SELECT tests.assert_true(
  EXISTS (
    SELECT 1 FROM pg_index i
      JOIN pg_class c ON c.oid = i.indrelid
      JOIN pg_namespace n ON n.oid = c.relnamespace
     WHERE n.nspname = 'public' AND c.relname = 'conversion_claims'
       AND i.indisunique
       -- attname is name[]; ARRAY[...] is text[]. There is no name[] = text[]
       -- operator, so cast the aggregate. This suite had never been executed
       -- against a real PostgreSQL until now.
       AND (SELECT array_agg(a.attname::text ORDER BY a.attname)
              FROM unnest(i.indkey) k
              JOIN pg_attribute a ON a.attrelid = c.oid AND a.attnum = k)
           = ARRAY['provider', 'reference']
  ),
  'a UNIQUE index on (provider, reference) exists — the identity is the database''s, not the browser''s');

SELECT tests.assert_true(
  (SELECT relrowsecurity FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public' AND c.relname = 'conversion_claims'),
  'row level security is enabled on conversion_claims');

-- ---------------------------------------------------------------------------
-- GROUP 2: claim is idempotent and preserves history
-- ---------------------------------------------------------------------------
-- Same reference, same provider: first claim wins, second is told already_claimed
-- (this is the second-tab / reload / concurrent-request / duplicate-webhook case).
SELECT tests.assert_eq(
  (public.claim_purchase_conversion(
     current_setting('test.conv.biz')::uuid, 'paystack', 'conv_same_ref',
     'starter', 1612500, 'NGN', 'test') ->> 'claimed')::boolean,
  true,
  'first claim for a reference succeeds');

SELECT tests.assert_eq(
  (public.claim_purchase_conversion(
     current_setting('test.conv.biz')::uuid, 'paystack', 'conv_same_ref',
     'starter', 1612500, 'NGN', 'test') ->> 'already_claimed')::boolean,
  true,
  'second claim for the same reference is refused (no duplicate conversion)');

SELECT tests.assert_eq(
  (SELECT count(*)::int FROM public.conversion_claims
    WHERE provider = 'paystack' AND reference = 'conv_same_ref'),
  1,
  'exactly one row exists after two claims');

-- History: the refused claim must not rewrite the original row.
DO $hist$
DECLARE
  v_first timestamptz;
  v_second timestamptz;
BEGIN
  SELECT claimed_at INTO v_first FROM public.conversion_claims
   WHERE provider = 'paystack' AND reference = 'conv_same_ref';
  PERFORM public.claim_purchase_conversion(
    current_setting('test.conv.biz')::uuid, 'paystack', 'conv_same_ref',
    'scale', 999, 'USD', 'test');
  SELECT claimed_at INTO v_second FROM public.conversion_claims
   WHERE provider = 'paystack' AND reference = 'conv_same_ref';
  PERFORM tests.assert_eq(v_second, v_first, 'a refused claim leaves claimed_at untouched');
END $hist$;

-- ---------------------------------------------------------------------------
-- GROUP 3: a rejected claim does not consume the identity
-- ---------------------------------------------------------------------------
-- value_cents must be positive; the failure aborts the insert, so the identity
-- stays available for the legitimate retry that follows. This is the database
-- half of "a blocked conversion must not consume the unique conversion identity".
SELECT tests.assert_raises(
  $sql$SELECT public.claim_purchase_conversion(
        current_setting('test.conv.biz')::uuid, 'paystack', 'conv_retry_ref',
        'starter', 0, 'NGN', 'test')$sql$,
  'a non-positive conversion value is rejected');

SELECT tests.assert_eq(
  (public.claim_purchase_conversion(
     current_setting('test.conv.biz')::uuid, 'paystack', 'conv_retry_ref',
     'starter', 1612500, 'NGN', 'test') ->> 'claimed')::boolean,
  true,
  'the legitimate retry still claims the identity after a rejected attempt');

-- ---------------------------------------------------------------------------
-- GROUP 4: distinct references and distinct providers are distinct conversions
-- ---------------------------------------------------------------------------
SELECT tests.assert_eq(
  (public.claim_purchase_conversion(
     current_setting('test.conv.biz')::uuid, 'paystack', 'conv_ref_one',
     'starter', 100, 'NGN', 'test') ->> 'claimed')::boolean,
  true,
  'reference one claims');

SELECT tests.assert_eq(
  (public.claim_purchase_conversion(
     current_setting('test.conv.biz')::uuid, 'paystack', 'conv_ref_two',
     'starter', 200, 'NGN', 'test') ->> 'claimed')::boolean,
  true,
  'a different reference claims independently');

SELECT tests.assert_eq(
  (public.claim_purchase_conversion(
     current_setting('test.conv.biz')::uuid, 'paddle', 'conv_ref_one',
     'starter', 300, 'USD', 'test') ->> 'claimed')::boolean,
  true,
  'the same reference string from a different provider is a different identity');

-- ---------------------------------------------------------------------------
-- GROUP 5: no browser session can write, and the read is tenant-scoped
-- ---------------------------------------------------------------------------
-- Seed a real conversion in the second tenant. Without this positive control,
-- an empty result could pass simply because the target tenant had no rows.
SELECT public.claim_purchase_conversion(
  current_setting('test.conv.biz_b')::uuid, 'paystack', 'conv_other_tenant',
  'starter', 500, 'NGN', 'fixture');

SET LOCAL ROLE authenticated;

SELECT tests.set_user(current_setting('test.conv.owner')::uuid);

SELECT tests.assert_call_denied(
  $sql$SELECT public.claim_purchase_conversion(
        current_setting('test.conv.biz')::uuid, 'paystack', 'conv_from_browser',
        'starter', 1612500, 'NGN', 'browser')$sql$,
  'an authenticated browser session cannot claim a conversion identity');

SELECT tests.assert_call_denied(
  $sql$INSERT INTO public.conversion_claims (business_id, provider, reference, value_cents, currency)
      VALUES (current_setting('test.conv.biz')::uuid, 'paystack', 'conv_direct_insert', 1, 'NGN')$sql$,
  'an authenticated browser session cannot insert into conversion_claims directly');

SELECT tests.assert_call_denied(
  $sql$SELECT count(*) FROM public.conversion_claims$sql$,
  'an authenticated browser session cannot read conversion_claims');

-- The reconciliation read is available, but only for the caller's own business.
SELECT tests.assert_true(
  (SELECT count(*) FROM public.list_business_conversions(current_setting('test.conv.biz')::uuid)) > 0,
  'a member reads their own business conversions');

SELECT tests.assert_true(
  NOT public.is_business_member(current_setting('test.conv.biz_b')::uuid),
  'the owner is not a member of the second business');

DO $cross_tenant$
DECLARE
  v_count integer;
BEGIN
  SELECT count(*)::integer INTO v_count
    FROM public.list_business_conversions(current_setting('test.conv.biz_b')::uuid);

  RAISE EXCEPTION 'TEST FAIL: cross-tenant conversion read returned % rows; expected explicit denial (SQLSTATE 42501)', v_count;
EXCEPTION
  WHEN SQLSTATE '42501' THEN
    RAISE NOTICE 'ok (denied): a member of another business cannot read its conversion history';
END
$cross_tenant$;

RESET ROLE;

DO $done$
BEGIN
  RAISE NOTICE 'ALL CONVERSION IDENTITY CHECKS PASSED';
END $done$;

ROLLBACK;
