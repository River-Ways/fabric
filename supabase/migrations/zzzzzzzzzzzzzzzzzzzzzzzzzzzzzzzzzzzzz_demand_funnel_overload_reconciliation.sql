-- ===========================================================================
-- demand_funnel — reconcile the stale overload (CL-44)
-- ===========================================================================
-- THE DEFECT, MEASURED
-- `src/lib/demand.ts` calls `rpc('demand_funnel', { p_business })`. Live that
-- returns PGRST202 and the demand funnel renders empty. The prior session
-- recorded the function as "exists under a different signature" on the strength
-- of a ZERO-ARGUMENT call returning 42501. Re-measured against live with proper
-- controls, that reading was half right and led to the wrong conclusion:
--
--   demand_funnel()            -> 42501 permission denied   (an overload EXISTS)
--   demand_funnel(p_business)  -> PGRST202 no matches
--   demand_funnel(p_business,p_from,p_to) -> PGRST202 no matches
--   control, known-present rpc, zero-arg  -> PGRST202       (requires args)
--   control, known-absent  rpc, zero-arg  -> PGRST202
--
-- The canonical definition in this repo is 3-arg with `p_business` REQUIRED:
--   demand_funnel(p_business uuid, p_from timestamptz DEFAULT ..., p_to ...)
-- A function with a required parameter cannot be called with zero arguments, so
-- if the canonical existed live the zero-arg probe would have been PGRST202 and
-- the `{p_business}` probe would have been 42501. The measurements are the
-- exact opposite. Live therefore holds a DIFFERENT, older function that accepts
-- zero arguments and does NOT accept `p_business`.
--
-- WHY DROPPING THE STALE OVERLOAD IS THE SAFE RECONCILIATION
--   * No caller anywhere uses the zero-arg form — the only reference to
--     `demand_funnel` in src/ or supabase/functions/ is the `{p_business}` call.
--   * The canonical 3-arg function is created by `zzzaaa_demand_capture.sql`,
--     which sorts BEFORE this file, so the canonical exists by the time this
--     runs. This file does not re-declare the body; it reconciles the overload
--     set and then ASSERTS the canonical survived, so it cannot leave the
--     database with no function at all.
--   * The enumeration excludes the canonical identity signature, so the
--     canonical can never be the thing dropped.
--   * Idempotent: on a database that already has only the canonical overload it
--     is a no-op, and re-running changes nothing.
--
-- WHY NOT POINT THE FRONTEND AT THE LIVE SIGNATURE
-- Its parameter names are not recoverable read-only, and it is stale — the
-- demand module's other reads (demand_revenue, demand_pipeline) are canonical.
-- Pointing the client at an unknown older contract to satisfy a probe would
-- trade a known-good call for a guess.
-- ===========================================================================

do $do$
declare
  r record;
  -- Types only. pg_get_function_identity_arguments() includes parameter NAMES
  -- ("p_business uuid, …"), so comparing against it would never match the
  -- canonical and would drop the canonical itself. oidvectortypes(proargtypes)
  -- is the names-free type list, which is the identity we actually mean.
  v_canonical constant text := 'uuid, timestamp with time zone, timestamp with time zone';
  v_dropped text[] := array[]::text[];
  v_canonical_present boolean := false;
begin
  for r in
    select p.oid,
           oidvectortypes(p.proargtypes) as types,
           pg_get_function_identity_arguments(p.oid) as ident
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname = 'demand_funnel'
  loop
    if r.types = v_canonical then
      v_canonical_present := true;
    else
      execute format('drop function if exists public.demand_funnel(%s)', r.ident);
      v_dropped := v_dropped || coalesce(nullif(r.ident, ''), '(zero-arg)');
    end if;
  end loop;

  if array_length(v_dropped, 1) > 0 then
    raise notice 'demand_funnel: dropped % stale overload(s): %',
      array_length(v_dropped, 1), array_to_string(v_dropped, '; ');
  end if;

  -- Self-asserting: this migration may not leave the database without the
  -- canonical function. If it is missing, the chain order is wrong and that
  -- must fail loudly rather than silently delete the only implementation.
  if not v_canonical_present then
    raise exception 'demand_funnel(%): canonical overload is missing — expected zzzaaa_demand_capture.sql to run first', v_canonical;
  end if;
end $do$;
