-- Regression: deny-all table privileges must follow PostgreSQL policy command
-- semantics, including WITH CHECK (not only USING).
BEGIN;

CREATE TABLE public.__ads_gate_policy_classifier_probe (id integer);
ALTER TABLE public.__ads_gate_policy_classifier_probe ENABLE ROW LEVEL SECURITY;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.__ads_gate_policy_classifier_probe TO authenticated;
CREATE POLICY ads_gate_probe_all_false_using_true_check
  ON public.__ads_gate_policy_classifier_probe
  FOR ALL
  USING (false)
  WITH CHECK (true);

DO $ads_gate_policy_classifier_probe$
DECLARE
  v_oid oid := 'public.__ads_gate_policy_classifier_probe'::regclass;
  v_is_deny_all boolean;
BEGIN
  SELECT NOT EXISTS (
    SELECT 1
    FROM pg_policy p
    WHERE p.polrelid = v_oid
      AND p.polpermissive
      AND CASE p.polcmd
        WHEN 'r' THEN coalesce(pg_get_expr(p.polqual, p.polrelid), 'true') <> 'false'
        WHEN 'a' THEN coalesce(pg_get_expr(p.polwithcheck, p.polrelid), 'true') <> 'false'
        WHEN 'w' THEN
          coalesce(pg_get_expr(p.polqual, p.polrelid), 'true') <> 'false'
          AND coalesce(pg_get_expr(p.polwithcheck, p.polrelid), pg_get_expr(p.polqual, p.polrelid), 'true') <> 'false'
        WHEN 'd' THEN coalesce(pg_get_expr(p.polqual, p.polrelid), 'true') <> 'false'
        WHEN '*' THEN
          coalesce(pg_get_expr(p.polqual, p.polrelid), 'true') <> 'false'
          OR coalesce(pg_get_expr(p.polwithcheck, p.polrelid), pg_get_expr(p.polqual, p.polrelid), 'true') <> 'false'
        ELSE false
      END
  ) INTO v_is_deny_all;

  IF v_is_deny_all THEN
    RAISE EXCEPTION 'FOR ALL USING(false) WITH CHECK(true) was incorrectly classified as deny-all';
  END IF;

  IF NOT has_table_privilege('authenticated', v_oid, 'INSERT') THEN
    RAISE EXCEPTION 'policy classifier probe lost its legitimate INSERT grant';
  END IF;
END
$ads_gate_policy_classifier_probe$;

-- Re-run the final-order invariant independently across every public table.
DO $ads_gate_deny_all_privileges$
DECLARE
  v_offender text;
BEGIN
  SELECT string_agg(c.relname, ', ')
    INTO v_offender
  FROM pg_class c
  JOIN pg_namespace n ON n.oid = c.relnamespace
  WHERE n.nspname = 'public'
    AND c.relkind = 'r'
    AND c.relrowsecurity
    AND NOT EXISTS (
      SELECT 1
      FROM pg_policy p
      WHERE p.polrelid = c.oid
        AND p.polpermissive
        AND CASE p.polcmd
          WHEN 'r' THEN coalesce(pg_get_expr(p.polqual, p.polrelid), 'true') <> 'false'
          WHEN 'a' THEN coalesce(pg_get_expr(p.polwithcheck, p.polrelid), 'true') <> 'false'
          WHEN 'w' THEN
            coalesce(pg_get_expr(p.polqual, p.polrelid), 'true') <> 'false'
            AND coalesce(pg_get_expr(p.polwithcheck, p.polrelid), pg_get_expr(p.polqual, p.polrelid), 'true') <> 'false'
          WHEN 'd' THEN coalesce(pg_get_expr(p.polqual, p.polrelid), 'true') <> 'false'
          WHEN '*' THEN
            coalesce(pg_get_expr(p.polqual, p.polrelid), 'true') <> 'false'
            OR coalesce(pg_get_expr(p.polwithcheck, p.polrelid), pg_get_expr(p.polqual, p.polrelid), 'true') <> 'false'
          ELSE false
        END
    )
    AND (
      has_table_privilege('anon', c.oid, 'SELECT')
      OR has_table_privilege('anon', c.oid, 'INSERT')
      OR has_table_privilege('anon', c.oid, 'UPDATE')
      OR has_table_privilege('anon', c.oid, 'DELETE')
      OR has_table_privilege('authenticated', c.oid, 'SELECT')
      OR has_table_privilege('authenticated', c.oid, 'INSERT')
      OR has_table_privilege('authenticated', c.oid, 'UPDATE')
      OR has_table_privilege('authenticated', c.oid, 'DELETE')
    );

  IF v_offender IS NOT NULL THEN
    RAISE EXCEPTION 'deny-all tables still grant browser CRUD: %', v_offender;
  END IF;
END
$ads_gate_deny_all_privileges$;

-- The real platform error table is intentionally deny-all for direct browser
-- access; the final-order closure must leave no CRUD grants on it.
DO $ads_gate_platform_error_privileges$
DECLARE
  v_oid oid := to_regclass('public.platform_error_events');
BEGIN
  IF v_oid IS NULL THEN
    RAISE EXCEPTION 'platform_error_events is missing from the replay schema';
  END IF;
  IF has_table_privilege('anon', v_oid, 'SELECT')
     OR has_table_privilege('anon', v_oid, 'INSERT')
     OR has_table_privilege('anon', v_oid, 'UPDATE')
     OR has_table_privilege('anon', v_oid, 'DELETE')
     OR has_table_privilege('authenticated', v_oid, 'SELECT')
     OR has_table_privilege('authenticated', v_oid, 'INSERT')
     OR has_table_privilege('authenticated', v_oid, 'UPDATE')
     OR has_table_privilege('authenticated', v_oid, 'DELETE') THEN
    RAISE EXCEPTION 'platform_error_events still grants direct browser CRUD';
  END IF;
END
$ads_gate_platform_error_privileges$;

ROLLBACK;
