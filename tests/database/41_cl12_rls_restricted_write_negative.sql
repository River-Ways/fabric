-- CL-12 privileged-versus-RLS negative control.
--
-- ISOLATED TEST DATABASE ONLY.  DO NOT RUN ON PRODUCTION.
-- Invocation on a disposable PostgreSQL 17 replica:
--   psql -v ON_ERROR_STOP=1 -c "SET cl12.isolated_replica = 'on'" \
--        -f tests/database/41_cl12_rls_restricted_write_negative.sql
--
-- WHY THIS EXISTS:
-- tests/database/40_cl12_table_rls_intent.sql requires authenticated to
-- have NO direct INSERT privilege on budget_allocations. With those ACLs,
-- an ordinary INSERT stops at the table GRANT check (permission denied)
-- before reaching its deny-all RLS policies. A genuine RLS negative control
-- needs a TEMPORARY GRANT on the isolated replica.
-- This file runs all changes in a single transaction, then ROLLBACK.
-- Do not add it to the production migration set.
--
-- Prerequisites: table restored, ENABLE ROW LEVEL SECURITY, zero policies.
-- Assumption: replica runner can GRANT table INSERT as owner/admin.
\set ON_ERROR_STOP on

BEGIN;

DO $cl12_preflight$
DECLARE
    v_oid oid := to_regclass('public.budget_allocations');
    v_has_rls boolean;
    v_policy_count integer;
BEGIN
    IF current_setting('cl12.isolated_replica', true) IS DISTINCT FROM 'on' THEN
        RAISE EXCEPTION 'CL-12 requires explicit cl12.isolated_replica=on; refusing non-replica run';
    END IF;
    IF v_oid IS NULL THEN
        RAISE EXCEPTION 'CL-12 budget_allocations table absent';
    END IF;
    SELECT relrowsecurity INTO v_has_rls FROM pg_class WHERE oid = v_oid;
    SELECT count(*) INTO v_policy_count FROM pg_policies
     WHERE schemaname = 'public' AND tablename = 'budget_allocations';
    IF v_has_rls IS DISTINCT FROM true OR v_policy_count <> 0 THEN
        RAISE EXCEPTION 'CL-12 baseline must have RLS enabled and zero policies (rls=%, policies=%)',
            v_has_rls, v_policy_count;
    END IF;
    IF NOT has_schema_privilege('authenticated', 'public', 'USAGE') THEN
        RAISE EXCEPTION 'CL-12 ACL-shaped replica missing authenticated public schema USAGE';
    END IF;
    IF has_table_privilege('authenticated', v_oid, 'INSERT') THEN
        RAISE EXCEPTION 'CL-12 baseline unexpectedly already grants authenticated INSERT';
    END IF;
END
$cl12_preflight$;

-- Only the isolated transaction grants this right; rollback restores ACLs.
GRANT INSERT ON TABLE public.budget_allocations TO authenticated;

SET LOCAL ROLE authenticated;
SELECT set_config('request.jwt.claim.sub',
                  'e1000000-0000-0000-0000-000000000003', true);

DO $cl12_write$
DECLARE
    v_state text;
    v_message text;
BEGIN
    IF current_user <> 'authenticated' THEN
        RAISE EXCEPTION 'CL-12 must test as authenticated, not as table owner';
    END IF;
    IF NOT has_table_privilege(current_user, 'public.budget_allocations', 'INSERT') THEN
        RAISE EXCEPTION 'CL-12 temporary INSERT grant did not take effect';
    END IF;

    -- Foreign key need not resolve: RLS WITH CHECK rejects this before FK
    -- and NOT NULL checks.  The explicit UUID avoids default-expression grants.
    BEGIN
        INSERT INTO public.budget_allocations (id, budget_id, amount)
        VALUES ('e2222222-2222-2222-2222-222222222222',
                'e1111111-1111-1111-1111-111111111111', 1);
    EXCEPTION WHEN OTHERS THEN
        GET STACKED DIAGNOSTICS v_state = RETURNED_SQLSTATE,
                                v_message = MESSAGE_TEXT;
        IF v_state <> '42501' OR
           position('row-level security policy' in lower(v_message)) = 0 THEN
            RAISE EXCEPTION 'CL-12 wrong failure: state %, message %',
                v_state, v_message;
        END IF;
        RAISE NOTICE 'CL-12 authenticated INSERT reached and was denied by RLS as intended (%)', v_state;
        RETURN;
    END;

    RAISE EXCEPTION 'CL-12 RLS BREACH: authenticated INSERT unexpectedly succeeded';
END
$cl12_write$;

RESET ROLE;
ROLLBACK;

-- A second, independent invocation of test 40 must still observe no
-- authenticated INSERT grants after this transaction rolls back.
