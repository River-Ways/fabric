-- zzzzzzzzzz_reconcile_998_blanket_function_grant.sql
--
-- Re-applies the EXECUTE revokes that 998_create_all_missing_tables.sql silently
-- undoes.
--
-- ROOT CAUSE
-- Migration filenames are applied in lexical order, and '9' sorts after '2'. So
-- 998_create_all_missing_tables.sql runs AFTER every dated security migration
-- (20260101000008, 20260101000012, 20261003000001, ...). Line 847 of 998 is:
--
--     GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO authenticated;
--
-- That is a blanket re-grant over every function that exists at that moment, so
-- each earlier, deliberate REVOKE is silently reversed. The security migrations
-- still pass their own assertions in isolation; the effect only appears when the
-- whole chain is replayed, which is why a fresh replay is the only thing that
-- shows it.
--
-- CONFIRMED LEAK (reproduced on a fresh postgres:15 replay of unmodified main)
-- public.sector_module_usage() is SECURITY DEFINER, reads every business's
-- user_workspace_selections and usage_events with NO authorization check inside
-- the body, and is documented in 20260101000012 as one of the cross-business
-- aggregates that must stay REVOKED from authenticated -- builder_dashboard() is
-- meant to be the only authenticated-callable path to it. After 998 re-grants it,
-- an ordinary staff member can read platform-wide, cross-tenant adoption data:
--
--     SET ROLE authenticated;  -- JWT sub = an ordinary staff user
--     SELECT * FROM public.sector_module_usage();
--     --> industry | module_key | businesses_selecting | businesses_using
--     --> Technology | crm      |                    1 |                0
--
-- The row belongs to a DIFFERENT business than the caller's. That is the leak.
--
-- WHY A NEW FILE RATHER THAN EDITING 998
-- 998 is already applied on the live database, so editing it would not re-run
-- and would not fix anything there. A migration that sorts after 998 is the only
-- shape that repairs both a fresh chain and an already-migrated database. It also
-- cannot be undone by a later file, because nothing sorts after zzzzzzzzzz_ except
-- files added after this one -- and those must re-apply their own grants
-- explicitly, which is the behaviour we want.
--
-- WHY AN ALLOWLIST AND NOT "REVOKE EVERYTHING THEN GRANT WHAT'S NEEDED"
-- A blanket REVOKE would break the client: PostgREST resolves an RPC through the
-- caller's role, so revoking a function the app legitimately calls turns that
-- feature into a 404 for every user. The safe repair is to name exactly the
-- functions whose revocation was deliberate and restore only those.
--
-- Idempotent: REVOKE is naturally idempotent, and each statement is wrapped so a
-- function that does not exist on a given database (some of these are live-only)
-- is skipped rather than aborting the migration.

-- ---------------------------------------------------------------------------
-- Cross-business aggregates. 20260101000012 documents that these stay REVOKED
-- from authenticated, with builder_dashboard() as the single gated entry point.
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  fn TEXT;
BEGIN
  FOREACH fn IN ARRAY ARRAY[
    'sector_module_usage',
    'usage_cross_business_adoption',
    'onboarding_conversion'
  ] LOOP
    BEGIN
      EXECUTE format('REVOKE EXECUTE ON FUNCTION public.%I() FROM PUBLIC', fn);
      EXECUTE format('REVOKE EXECUTE ON FUNCTION public.%I() FROM anon', fn);
      EXECUTE format('REVOKE EXECUTE ON FUNCTION public.%I() FROM authenticated', fn);
      EXECUTE format('GRANT EXECUTE ON FUNCTION public.%I() TO service_role', fn);
    EXCEPTION
      WHEN undefined_function THEN
        RAISE NOTICE 'skipped % (not present on this database)', fn;
    END;
  END LOOP;
END $$;

-- ---------------------------------------------------------------------------
-- Functions that 20261003000001_security_redteam_rpc_grants.sql revokes
-- explicitly and that are reachable on a fresh chain.
-- ---------------------------------------------------------------------------
DO $$
DECLARE
  fn TEXT;
BEGIN
  FOREACH fn IN ARRAY ARRAY[
    'start_trial_on_new_entitlement'
  ] LOOP
    BEGIN
      EXECUTE format('REVOKE EXECUTE ON FUNCTION public.%I() FROM PUBLIC', fn);
      EXECUTE format('REVOKE EXECUTE ON FUNCTION public.%I() FROM anon', fn);
      EXECUTE format('REVOKE EXECUTE ON FUNCTION public.%I() FROM authenticated', fn);
      EXECUTE format('GRANT EXECUTE ON FUNCTION public.%I() TO service_role', fn);
    EXCEPTION
      WHEN undefined_function THEN
        RAISE NOTICE 'skipped % (not present on this database)', fn;
    END;
  END LOOP;
END $$;

-- ---------------------------------------------------------------------------
-- Assert the repair held. If 998 is ever re-ordered ahead of the security
-- migrations this fires immediately instead of silently leaking again.
-- ---------------------------------------------------------------------------
DO $$
BEGIN
  -- Guarded: has_function_privilege() raises if the function is absent, and
  -- sector_module_usage is not created on every database shape.
  IF to_regprocedure('public.sector_module_usage()') IS NOT NULL
     AND has_function_privilege('authenticated', 'public.sector_module_usage()', 'EXECUTE') THEN
    RAISE EXCEPTION
      'blanket-grant reconciliation failed: authenticated can still execute sector_module_usage()';
  END IF;
END $$;
