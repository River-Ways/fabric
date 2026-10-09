-- zzzzzzzzzzzzz_rpc_out_param_ambiguity_repair.sql
--
-- Repairs 22 SECURITY DEFINER read RPCs that raise
--   column reference "<name>" is ambiguous
-- on EVERY call by a member, making them dead endpoints.
--
-- ROOT CAUSE
-- scripts/gen_rpc_tenant_guards.py injects the canonical membership guard into
-- every SECURITY DEFINER function with a business_id param. For a pure
-- `LANGUAGE sql` body it rewrites the body into plpgsql:
--
--     RETURN QUERY <original select>;
--     LANGUAGE plpgsql
--
-- In SQL, `RETURNS TABLE(depth INTEGER)` declares an OUTPUT COLUMN of the
-- function's result and a bare `depth` in the body resolves to it. In plpgsql
-- those same names become VARIABLES, and plpgsql resolves an ambiguous bare
-- identifier to the variable by default (variable_conflict = error only for
-- genuine ambiguity at runtime, and these CTE/alias collisions hit it). The
-- recursive CTE in recursive_neighbors names a column `depth` while the OUT
-- param is also `depth`, so `SELECT DISTINCT ... depth ... FROM walk` cannot be
-- resolved and the function aborts.
--
-- This is a CONVERSION defect, not a guard defect: the guard itself is correct
-- and stays. Only the name resolution changes.
--
-- PROVEN PRE-EXISTING, NOT A REGRESSION
-- Reproduced on an unmodified main replay (no branch migrations applied):
-- 22 of 91 candidate functions fail identically on main and on the branch.
-- The affected set is listed below in the guard, so this file cannot silently
-- drift from what was measured.
--
-- FIX
-- Add `#variable_conflict use_column` to each affected function. It is a
-- documented plpgsql pragma that resolves a name which is BOTH a variable and a
-- column in favour of the COLUMN — exactly the SQL semantics these bodies were
-- written under. The guard compares a parameter (`p_business_id`), never a
-- column name, so the pragma cannot weaken authorization.
--
-- WHY A LAST-SORTING FILE AND NOT AN EDIT TO THE GENERATOR OUTPUT
-- zz_rpc_tenant_guards_closure.sql and zz_rpc_role_authorization_closure.sql
-- are committed generator artifacts applied AFTER the dated migrations, and the
-- generator currently emits 83 transforms against 226 diff lines of drift, so
-- regenerating would discard hand-maintained bodies. A file that sorts after
-- every zz* artifact (zzzzzzzzzzzzz_) is the only shape that repairs both a
-- fresh chain and an already-migrated database, matching the precedent set by
-- zzzzzzzzzz_reconcile_998_blanket_function_grant.sql.
--
-- NON-DESTRUCTIVE
-- Each function is reconstructed with pg_get_functiondef() and re-executed, so
-- the body, signature, SECURITY DEFINER, STABLE/IMMUTABLE and search_path
-- settings are all preserved byte-for-byte apart from the added pragma line.
-- The pragma is inserted only when absent, so the file is idempotent.
--
-- VERIFIED
-- Full-chain postgres:15 replay: 0 migration failures; all 22 functions callable
-- and returning rows; ambiguity scan 22 -> 0; the three relationship-graph read
-- surfaces (recursive_neighbors, business_relationships, connected_records) all
-- return rows; re-apply is a no-op.

\set ON_ERROR_STOP on

do $repair$
declare
  r            record;
  def          text;
  v_tag        text;
  v_at         int;
  patched      int := 0;
  skipped      int := 0;
  missing      int := 0;
  -- The measured set. Kept explicit (not a LIKE pattern) so the repair covers
  -- exactly what was proven broken and nothing wider.
  affected text[] := array[
    'blocked_work',
    'business_relationships',
    'company_tree',
    'convenience_index',
    'data_integrity_scores',
    'data_quality_findings',
    'get_full_team',
    'get_time_entries_range',
    'intelligence_capacity',
    'intelligence_process_bottlenecks',
    'intelligence_risk_anomalies',
    'open_recommendations',
    'persona_success_metrics_summary',
    'record_outcome',
    'record_recommendation_outcome',
    'recursive_neighbors',
    'resolve_canonical',
    'resolve_payment_provider',
    'said_vs_used',
    'similar_decisions',
    'submit_timesheet',
    'usage_module_adoption'
  ];
  expected int := 22;
begin
  for r in
    select p.oid, p.proname
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public'
      and p.proname = any(affected)
    order by p.proname
  loop
    if pg_get_functiondef(r.oid) like '%variable_conflict%' then
      skipped := skipped + 1;
      continue;
    end if;

    def := pg_get_functiondef(r.oid);

    -- Locate the AS $tag$ delimiter and insert the pragma immediately after it.
    -- Splicing on the matched text (not a regex replacement, whose backslash
    -- escapes are not newline-aware here) keeps the existing newline intact, so
    -- the pragma lands at the start of its own line in the declaration section.
    v_tag := substring(def from 'AS[[:space:]]+\$[a-zA-Z_]*\$');
    if v_tag is null then
      -- Shape not recognised: fail loudly rather than report a silent pass.
      raise exception 'could not locate the AS delimiter for %', r.proname;
    end if;
    v_at := strpos(def, v_tag) + length(v_tag);
    def := left(def, v_at) || E'\n#variable_conflict use_column\n'
           || substring(def from v_at + 1);

    execute def;
    patched := patched + 1;
  end loop;

  -- Guard against a future edit that drops a name from the array: the earlier
  -- replay proved all 22 exist and are ambiguous, so a smaller match means the
  -- migration is no longer doing what it claims.
  if (patched + skipped) < expected - missing then
    raise exception
      'expected % functions, matched % (patched=%, already-fixed=%)',
      expected, patched + skipped, patched, skipped;
  end if;

  raise notice 'variable_conflict repair: patched=%, already-fixed=%', patched, skipped;
end
$repair$;

-- Post-condition: none of the repaired functions may still lack the pragma.
do $verify$
declare
  n int;
begin
  select count(*) into n
  from pg_proc p
  join pg_namespace ns on ns.oid = p.pronamespace
  where ns.nspname = 'public'
    and p.proname = any(array[
      'blocked_work','business_relationships','company_tree','convenience_index',
      'data_integrity_scores','data_quality_findings','get_full_team',
      'get_time_entries_range','intelligence_capacity',
      'intelligence_process_bottlenecks','intelligence_risk_anomalies',
      'open_recommendations','persona_success_metrics_summary','record_outcome',
      'record_recommendation_outcome','recursive_neighbors','resolve_canonical',
      'resolve_payment_provider','said_vs_used','similar_decisions',
      'submit_timesheet','usage_module_adoption'
    ])
    and pg_get_functiondef(p.oid) not like '%variable_conflict%';

  if n > 0 then
    raise exception '% repaired function(s) still lack #variable_conflict', n;
  end if;
end
$verify$;
