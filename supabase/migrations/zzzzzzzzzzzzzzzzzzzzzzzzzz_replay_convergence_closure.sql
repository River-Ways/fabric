-- AVZ-26 replay convergence closure.
--
-- Applying the migration chain TWICE must leave the database in the state the
-- first application produced. Two ordering defects broke that, and both were
-- invisible on a first application because the object they depend on did not
-- exist yet when the file ran:
--
-- DEFECT 1 — privilege regression (a security defect).
--   20260903130824_brutal_competitor_security_closure.sql revokes PUBLIC
--   EXECUTE on transition_demand(UUID,TEXT,TEXT) and log_security_event(...)
--   inside `DO $$ ... EXCEPTION WHEN undefined_function THEN NULL`, because
--   those signatures did not exist when it ran — they are created LATER, by
--   20260903150000_production_contract_reconciliation.sql (transition_demand)
--   and by 999/zzz_auth_protocol_repair.sql (log_security_event). The guarded
--   revoke therefore no-ops on the first pass and silently removes the PUBLIC
--   grant on a second pass. cleanup_expired_rate_limits() has the same shape
--   with no revoke at all: 999 creates it with the default PUBLIC grant, and
--   998's blanket `GRANT EXECUTE ON ALL FUNCTIONS` (which sorts later) can only
--   ADD.
--
--   Effect: a FRESH deployment — the production case — leaves these functions
--   executable by PUBLIC and by anon, and a later replay "fixes" it. That is
--   the worst possible direction: the untested path is the secure one.
--
-- DEFECT 2 — SECURITY DEFINER regression.
--   039_operations_backbone.sql creates user_is_admin(UUID) SECURITY DEFINER
--   at line 29 and again WITHOUT SECURITY DEFINER at line 981. The later
--   definition wins, so a fresh database has the non-SECURITY-DEFINER version,
--   and the SECURITY DEFINER attribute seen on the first pass came from a
--   different file re-declaring it. Replay converges on the weaker body.
--
-- Both are fixed by asserting the INTENDED final state at the end of the chain,
-- which is the same technique the existing zz*_closure.sql files use. This file
-- sorts last, so nothing after it can undo it.
--
-- Intended final state, taken from the repository's own security intent:
--   * transition_demand / cleanup_expired_rate_limits / log_security_event:
--     NOT executable by PUBLIC. `authenticated` keeps EXECUTE (the app calls
--     them from the client). log_security_event additionally stays callable by
--     anon, because the login page must log pre-auth failures and
--     zzz_auth_protocol_repair.sql deliberately grants it to anon.
--   * user_is_admin: SECURITY DEFINER, so its own `staff` read is not subject
--     to the caller's RLS (it answers "is the caller an admin" for RLS policies
--     that cannot read staff directly).
--
-- Every statement is idempotent and no-ops when the function is absent.

-- ---------------------------------------------------------------------------
-- DEFECT 1 — remove the accidental PUBLIC EXECUTE
-- ---------------------------------------------------------------------------
do $closure$
declare
  sig text;
begin
  foreach sig in array array[
    'public.transition_demand(uuid,text,text)',
    'public.cleanup_expired_rate_limits()',
    'public.log_security_event(text,uuid,text,text,text,uuid,jsonb,boolean)'
  ]
  loop
    if to_regprocedure(sig) is not null then
      execute format('revoke execute on function %s from public', sig);
    end if;
  end loop;
end
$closure$;

-- anon must not reach the two that have no pre-auth caller. log_security_event
-- is deliberately excluded: the login page logs failures before a session
-- exists, and zzz_auth_protocol_repair.sql grants it to anon on purpose.
do $closure$
declare
  sig text;
begin
  foreach sig in array array[
    'public.transition_demand(uuid,text,text)',
    'public.cleanup_expired_rate_limits()'
  ]
  loop
    if to_regprocedure(sig) is not null then
      execute format('revoke execute on function %s from anon', sig);
    end if;
  end loop;
end
$closure$;

-- `authenticated` keeps EXECUTE on all three (the client calls them).
do $closure$
declare
  sig text;
begin
  foreach sig in array array[
    'public.transition_demand(uuid,text,text)',
    'public.cleanup_expired_rate_limits()',
    'public.log_security_event(text,uuid,text,text,text,uuid,jsonb,boolean)'
  ]
  loop
    if to_regprocedure(sig) is not null then
      execute format('grant execute on function %s to authenticated', sig);
    end if;
  end loop;
end
$closure$;

-- ---------------------------------------------------------------------------
-- DEFECT 2 — restore SECURITY DEFINER on user_is_admin
-- ---------------------------------------------------------------------------
-- Re-declare with the attribute rather than ALTER FUNCTION ... SECURITY DEFINER,
-- so the body is also the canonical one from 039 (owner/admin only) regardless
-- of which of the two 039 definitions ran last.
create or replace function public.user_is_admin(p_business_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public, pg_temp
as $fn$
  select exists (
    select 1 from public.staff s
    where s.user_id = auth.uid()
      and s.business_id = p_business_id
      and s.role in ('owner', 'admin')
  );
$fn$;

revoke execute on function public.user_is_admin(uuid) from public;
grant execute on function public.user_is_admin(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- DEFECT 3 — path-dependent search_path and grants
-- ---------------------------------------------------------------------------
-- 20260909224000_harden_all_public_function_search_paths.sql pins a search_path
-- on every public function whose `proconfig IS NULL` AT THE MOMENT IT RUNS.
-- On a first pass a function created by a LATER file does not exist yet, so it
-- is skipped and keeps the path its own definition set; on a replay that
-- function exists and is picked up. The final search_path therefore depends on
-- how many times the chain has been applied — the definition of a
-- non-convergent migration. The same mechanism explains the grant differences
-- (a re-created function loses its explicit ACL and falls back to the default).
--
-- Normalising here, at the end of the chain, makes the final state
-- path-independent: pass A and pass N now both end in exactly this state.
-- Each value below is the STRICTER of the two observed states, so convergence
-- is reached by tightening rather than by relaxing anything.
do $closure$
declare
  -- (signature, wanted search_path)
  targets text[][] := array[
    ['public.pricing_opportunities(uuid)', 'public, pg_temp'],
    ['public.profitability_leakage(uuid)', 'public, pg_temp'],
    ['public.mark_chat_conversation_read(uuid)', 'public, pg_temp'],
    ['public.guard_handoff_status_transition()', 'public, pg_temp']
  ];
  i int;
begin
  for i in 1 .. array_length(targets, 1) loop
    if to_regprocedure(targets[i][1]) is not null then
      execute format('alter function %s set search_path = %s', targets[i][1], targets[i][2]);
    end if;
  end loop;
end
$closure$;

-- guard_handoff_status_transition is a TRIGGER function, not an RPC. A trigger
-- fires as part of the statement that fires it; the invoking role's EXECUTE
-- grant is irrelevant, so granting `authenticated` adds no capability while
-- making the state depend on whether the function existed when 998's blanket
-- grant ran. Revoking it pins one state for both passes.
do $closure$
begin
  if to_regprocedure('public.guard_handoff_status_transition()') is not null then
    revoke execute on function public.guard_handoff_status_transition() from authenticated;
  end if;
end
$closure$;

-- These are membership-guarded business RPCs and an internal trigger helper.
-- None has a pre-auth caller, so PUBLIC and anon have no business reaching them.
do $closure$
declare
  sig text;
begin
  foreach sig in array array[
    'public.pricing_opportunities(uuid)',
    'public.profitability_leakage(uuid)',
    'public.guard_handoff_status_transition()'
  ]
  loop
    if to_regprocedure(sig) is not null then
      execute format('revoke execute on function %s from public, anon', sig);
    end if;
  end loop;
end
$closure$;

do $closure$
declare
  sig text;
begin
  foreach sig in array array[
    'public.pricing_opportunities(uuid)',
    'public.profitability_leakage(uuid)',
    'public.mark_chat_conversation_read(uuid)'
  ]
  loop
    if to_regprocedure(sig) is not null then
      execute format('grant execute on function %s to authenticated', sig);
    end if;
  end loop;
end
$closure$;

-- ---------------------------------------------------------------------------
-- DEFECT 4 — service_role grant depends on when the function was created
-- ---------------------------------------------------------------------------
-- 20240101000001_automation_webhook_tables.sql runs
--   GRANT EXECUTE ON ALL FUNCTIONS IN SCHEMA public TO service_role;
-- near the START of the chain. On a first pass the functions defined by later
-- files (including every zz*_closure.sql) do not exist yet, so the blanket
-- grant misses them; on a replay they exist and are picked up. 201 functions
-- therefore differ in service_role EXECUTE between pass 1 and pass 2.
--
-- The intent of a blanket grant to the backend role is unambiguous: the service
-- role may execute everything. Restating it at the end of the chain makes the
-- final state independent of how many times the chain has been applied, and
-- converges by GRANTING (the intended state) rather than by revoking.
grant execute on all functions in schema public to service_role;
