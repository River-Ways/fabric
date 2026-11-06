-- Closure: make the injected tenant assertion null-safe for functions whose own
-- contract permits an omitted business id, and restore link_entities' graceful
-- denial.
--
-- FOUND BY: tests/database/14_operational_business_graph_e2e.sql (leg 4) and
-- tests/database/16_cross_module_journeys.sql (journey 8), both failing on the
-- same injected guard. Neither failure was environmental.
--
-- DEFECT 1 -- the injected assertion contradicted the DEFAULT NULL contract.
-- zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql injects
-- `PERFORM public.assert_business_access(p_business_id);` into every
-- authenticated-callable SECURITY DEFINER function that accepts p_business_id,
-- and assert_business_access raises on NULL. Eight of those functions declare
-- `p_business_id uuid DEFAULT NULL` deliberately: the caller may omit it and
-- the function resolves the business from get_current_staff() itself. For those
-- eight, the injected line made the documented default call path raise.
--
-- MEASURED on a freshly migrated database, as an authenticated member, with
-- otherwise-correct arguments:
--   create_invoice(...)          -> NOT_AUTHORIZED (expected total 215000)
--   record_invoice_payment(...)  -> NOT_AUTHORIZED
--   log_security_event(NULL,...) -> NOT_AUTHORIZED   <- pre-auth login logging
--   track_analytics_event(NULL)  -> NOT_AUTHORIZED
-- log_security_event matters most: it is called BEFORE a session exists, so it
-- can never pass a business id, and zzz_auth_protocol_repair.sql had already
-- re-made it pre-auth-aware. The assertion silently undid that fix.
--
-- WHY THE ASSERTION KEEPS RAISING ON NULL. The obvious repair -- make
-- assert_business_access itself treat NULL as a no-op -- is wrong, and
-- tests/database/32_tenant_rpc_authorization.sql proves why: that suite asserts
-- `assert_business_access(NULL)` is DENIED, which is the closure's intended
-- contract and the reason the closure standardised on raising. Relaxing the
-- helper would trade one failing suite for another and weaken a security
-- control. So the helper is left exactly as the closure defined it, and the
-- null-safety is applied at the eight call sites whose own contract requires
-- it.
--
-- The rewrite below is deliberately generic rather than eight hand-edited
-- bodies: it wraps the injected line in `IF p_business_id IS NOT NULL THEN ...
-- END IF` for every function that (a) carries the injected line and (b) declares
-- p_business_id with DEFAULT NULL. That covers all eight, including any this
-- comment does not enumerate, and it cannot drift from the injected shape.
--
-- Not a weakening: each of the eight already guards itself. create_invoice,
-- record_invoice_payment, log_security_event and track_analytics_event resolve
-- the caller through get_current_staff() and return NOT_AUTHORIZED when it does
-- not resolve; cost_governor_rollup treats NULL as "all businesses" but is
-- reachable only by service_role; riverways_activity_feed is gated by
-- is_riverways_admin(). A non-member still fails those checks, and a caller who
-- DOES supply a business id still hits the assertion.
--
-- DEFECT 2 -- link_entities carried an assertion it must not have.
-- The closure's injection filter skips bodies already mentioning
-- is_business_member, auth.uid() or get_current_staff -- but the filter omitted
-- get_current_staff while the closure's own verification regex includes it.
-- link_entities guards itself with an explicit claims check plus
-- get_current_staff(), so it was injected by mistake.
--
-- The two guards then disagree by design. link_entities is a best-effort WRITER
-- on the event bus: its documented behaviour is that a browser non-member is
-- refused by returning without writing. The injected assertion raises 42501
-- instead, so journey 8's documented denial path aborted the whole matrix.
--
-- ORDERING. This file carries 26 leading `z` characters, one more than every
-- other migration including the 25-`z` closures, so it sorts last. That is
-- required for durability: the closure's injection loop re-injects on every
-- apply, so the corrections here must win however many times the chain is
-- replayed.

-- ---------------------------------------------------------------------------
-- 1. Null-safe the injected assertion where the function's contract allows NULL.
--    Idempotent: once wrapped, the bare form no longer matches.
-- ---------------------------------------------------------------------------
DO $nullsafe$
DECLARE
  r record;
  d text;
  needle text := 'PERFORM public.assert_business_access(p_business_id);';
  wrapped text := 'IF p_business_id IS NOT NULL THEN PERFORM public.assert_business_access(p_business_id); END IF;';
  n integer := 0;
BEGIN
  FOR r IN
    SELECT p.oid
    FROM pg_proc p
    JOIN pg_namespace nsp ON nsp.oid = p.pronamespace
    WHERE nsp.nspname = 'public'
      AND p.prosrc LIKE '%' || needle || '%'
      AND pg_get_function_arguments(p.oid) ~ 'p_business_id uuid DEFAULT NULL'
      AND p.prosrc NOT LIKE '%IF p_business_id IS NOT NULL THEN%'
  LOOP
    SELECT pg_get_functiondef(r.oid) INTO d;
    d := replace(d, needle, wrapped);
    EXECUTE d;
    n := n + 1;
  END LOOP;
  RAISE NOTICE 'null-safe tenant assertion applied to % function(s)', n;
END $nullsafe$;

-- ---------------------------------------------------------------------------
-- 2. Restore link_entities' canonical guard (graceful denial for non-members).
-- ---------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.link_entities(
  p_business_id uuid,
  p_source_type text,
  p_source_id uuid,
  p_relationship text,
  p_target_type text,
  p_target_id uuid,
  p_origin text default 'derived',
  p_confidence numeric default null,
  p_metadata jsonb default '{}'::jsonb
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, pg_temp
AS $fn$
DECLARE
  v_has_claims boolean;
BEGIN
  -- Server-side sessions (no JWT: triggers, cron, edge functions, webhooks)
  -- are authorized by design. A browser session — which always presents
  -- claims, even an empty set — must be a member of the target business, and
  -- is denied by returning rather than raising, because the event bus treats
  -- this writer as best-effort.
  v_has_claims :=
    (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb->>'sub')
    is not null;

  IF v_has_claims THEN
    IF NOT EXISTS (
      SELECT 1 FROM public.get_current_staff() cs
      WHERE cs.business_id = p_business_id
    ) THEN
      RETURN;
    END IF;
  END IF;

  INSERT INTO public.entity_relationships (
    business_id, source_type, source_id,
    relationship, target_type, target_id,
    origin, confidence, metadata
  )
  VALUES (
    p_business_id, p_source_type, p_source_id,
    p_relationship, p_target_type, p_target_id,
    p_origin, p_confidence, p_metadata
  )
  ON CONFLICT (business_id, source_type, source_id, relationship, target_type, target_id)
  DO UPDATE SET
    metadata = excluded.metadata,
    confidence = coalesce(excluded.confidence, entity_relationships.confidence);
END;
$fn$;

COMMENT ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb) IS
  'Create or update a relationship edge in the context graph. Internal server-side callers (no JWT) are authorized by design; browser callers must be members of the target business and are denied by returning.';

REVOKE ALL ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  FROM public, anon;

-- ---------------------------------------------------------------------------
-- 3. Verify both halves of the boundary survived.
-- ---------------------------------------------------------------------------
DO $verify$
BEGIN
  IF to_regprocedure('public.assert_business_access(uuid)') IS NULL THEN
    RAISE EXCEPTION 'closure failed: assert_business_access(uuid) is missing';
  END IF;
  IF to_regprocedure('public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)') IS NULL THEN
    RAISE EXCEPTION 'closure failed: link_entities is missing';
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_proc
    WHERE proname = 'link_entities' AND prosrc ILIKE '%assert_business_access%'
  ) THEN
    RAISE EXCEPTION 'closure failed: link_entities still carries the injected assertion';
  END IF;
  IF EXISTS (
    SELECT 1 FROM pg_proc
    WHERE proname = 'link_entities' AND prosrc NOT ILIKE '%get_current_staff%'
  ) THEN
    RAISE EXCEPTION 'closure failed: link_entities lost its membership guard';
  END IF;
  IF has_function_privilege('anon', 'public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)', 'EXECUTE') THEN
    RAISE EXCEPTION 'closure failed: anon can still reach link_entities';
  END IF;
  -- The helper itself must still refuse NULL, which is the closure's contract.
  IF NOT EXISTS (
    SELECT 1 FROM pg_proc
    WHERE proname = 'assert_business_access' AND prosrc ILIKE '%p_business_id IS NULL%'
  ) THEN
    RAISE EXCEPTION 'closure failed: assert_business_access no longer refuses NULL';
  END IF;
END $verify$;
