-- ===========================================================================
-- Confidentiality posture — make a policy change OBSERVABLE
-- ===========================================================================
-- WHY THIS EXISTS
-- `verify_production_contract.py` and `verify_production_columns.py` probe
-- OBJECTS and COLUMNS. Neither references a policy, RLS or pg_policy, so a
-- change that only alters a row-level policy is invisible to every live check
-- the project has. That is not theoretical: the recorded production evidence
-- for `copilot_messages` confidentiality was "anon read DENIED (42501)", which
-- is returned by the PRIVILEGE layer before any policy is consulted. Measured
-- with the business-wide defect deliberately restored, the anon probe returns
-- 42501 anyway, so it certified the grant and not the fix (CL-45).
--
-- This function closes that class. It is the only read-only way to observe a
-- policy, and it reports the DECLARED contract rather than an opinion: the
-- table->marker map below is the confidentiality contract, and the function
-- asserts reality against it. A future relaxation of any of these policies
-- fails this check instead of passing silently.
--
-- WHAT IT ASSERTS (per table, both conditions):
--   1. A permissive SELECT policy exists whose predicate carries the required
--      marker (the narrow rule is present, not merely intended).
--   2. NO permissive SELECT policy is business-wide-without-identity — i.e. it
--      reads `get_current_staff` while referencing neither `auth.uid` nor
--      `can_access_channel`. RLS policies are OR'd, so an ADDED wide policy is
--      a leak even when the narrow one is still present; condition 1 alone
--      would miss it.
--
-- SCOPE, STATED HONESTLY
-- Only tables whose contract is recipient- or channel-scoped are checked.
-- `handoffs` and `chat_conversations` are deliberately business-wide (shared
-- inboxes and business-visible handoffs) and are therefore NOT listed — this
-- is a declaration, not an omission. Adding a table here is how its
-- confidentiality becomes enforced.
--
-- SECURITY
-- Read-only: it selects from catalogs and never mutates. SECURITY DEFINER
-- (it must read pg_policy, which is not granted to clients), REVOKEd from
-- PUBLIC/anon/authenticated, GRANTed to service_role only. It returns no row
-- data, only policy shape, so it is safe to run against production.
--
-- SORT POSITION
-- 36 leading z's — after 998_create_all_missing_tables.sql (which GRANTs
-- EXECUTE on ALL FUNCTIONS to authenticated at line 847) and after every other
-- z-prefixed migration, so the REVOKE below is the last word.
-- ===========================================================================

CREATE OR REPLACE FUNCTION public.confidentiality_posture()
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public', 'pg_catalog', 'pg_temp'
AS $fn$
DECLARE
  -- The declared confidentiality contract: table -> the marker its permissive
  -- SELECT policy must carry. This map IS the contract; keep it in step with
  -- the *_read_confidentiality / *_authorization_closure migrations.
  v_contract constant text[][] := ARRAY[
    ['copilot_messages', 'auth.uid'],
    ['notifications',    'auth.uid'],
    ['messages',         'can_access_channel'],
    ['channels',         'can_access_channel'],
    ['channel_members',  'can_access_channel']
  ];
  v_tables text[] := ARRAY[]::text[];
  v_violations jsonb := '[]'::jsonb;
  v_details jsonb := '{}'::jsonb;
  i int;
  v_table text;
  v_marker text;
  v_exists boolean;
  v_has_marker boolean;
  v_wide int;
  v_select_policies text[];
BEGIN
  FOR i IN 1 .. array_length(v_contract, 1) LOOP
    v_table  := v_contract[i][1];
    v_marker := v_contract[i][2];
    v_tables := v_tables || v_table;

    -- Skip cleanly if the table is not in this schema revision.
    SELECT to_regclass('public.' || v_table) IS NOT NULL INTO v_exists;
    IF NOT v_exists THEN
      v_details := v_details || jsonb_build_object(
        v_table, jsonb_build_object('present', false, 'passed', false));
      v_violations := v_violations || to_jsonb(v_table || ': table not present');
      CONTINUE;
    END IF;

    SELECT COALESCE(array_agg(p.polname ORDER BY p.polname), ARRAY[]::text[])
    INTO v_select_policies
    FROM pg_policy p
    JOIN pg_class c ON c.oid = p.polrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public' AND c.relname = v_table AND p.polcmd IN ('r', '*');

    -- Condition 1: the narrow rule is actually present.
    SELECT EXISTS (
      SELECT 1
      FROM pg_policy p
      JOIN pg_class c ON c.oid = p.polrelid
      JOIN pg_namespace n ON n.oid = c.relnamespace
      WHERE n.nspname = 'public' AND c.relname = v_table
        AND p.polcmd IN ('r', '*')
        AND pg_get_expr(p.polqual, p.polrelid) LIKE '%' || v_marker || '%'
    ) INTO v_has_marker;

    -- Condition 2: nothing business-wide slipped in beside it.
    SELECT count(*)
    INTO v_wide
    FROM pg_policy p
    JOIN pg_class c ON c.oid = p.polrelid
    JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'public' AND c.relname = v_table
      AND p.polcmd IN ('r', '*')
      AND pg_get_expr(p.polqual, p.polrelid) LIKE '%get_current_staff%'
      AND pg_get_expr(p.polqual, p.polrelid) NOT LIKE '%auth.uid%'
      AND pg_get_expr(p.polqual, p.polrelid) NOT LIKE '%can_access_channel%';

    IF NOT v_has_marker THEN
      v_violations := v_violations
        || to_jsonb(v_table || ': no permissive SELECT policy carries "' || v_marker || '"');
    END IF;
    IF v_wide > 0 THEN
      v_violations := v_violations
        || to_jsonb(v_table || ': ' || v_wide || ' business-wide SELECT policy without an identity predicate');
    END IF;

    v_details := v_details || jsonb_build_object(
      v_table, jsonb_build_object(
        'present', true,
        'required_marker', v_marker,
        'marker_present', v_has_marker,
        'business_wide_policies', v_wide,
        'select_policies', to_jsonb(v_select_policies),
        'passed', v_has_marker AND v_wide = 0));
  END LOOP;

  RETURN jsonb_build_object(
    'checked_tables', to_jsonb(v_tables),
    'tables', v_details,
    'violations', v_violations,
    'passed', jsonb_array_length(v_violations) = 0);
END;
$fn$;

COMMENT ON FUNCTION public.confidentiality_posture() IS
  'Read-only confidentiality contract check: asserts each recipient/channel-scoped table has its required narrow SELECT policy AND no business-wide policy beside it. The only live-observable check for a policy-only change. service_role only.';

REVOKE ALL ON FUNCTION public.confidentiality_posture() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.confidentiality_posture() TO service_role;
