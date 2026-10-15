-- RPC overload-ambiguity closure.
--
-- `CREATE OR REPLACE FUNCTION` cannot replace a function whose identity
-- arguments differ: it ADDS an overload. When a database already holds an
-- older, shorter overload whose parameter NAMES are a subset of the canonical
-- signature's, a call that names those parameters matches BOTH candidates and
-- PostgreSQL refuses it:
--
--   ERROR: function public.save_meeting_decision(...) is not unique
--   HINT:  Could not choose a best candidate function.
--
-- That is worse than a missing function. PostgREST resolves named arguments by
-- name, so the frontend call fails permanently, and it fails the same way on
-- every re-apply — replaying the chain never cleans the overload up.
--
-- MEASURED on the live project (kgsgqvatyleetyquffya): save_meeting_decision
-- exists as (p_meeting_id uuid, p_decision_text text, p_rationale text) — a
-- strict parameter-name subset of the canonical (p_meeting_id, p_decision_text,
-- p_rationale, p_status). Confirmed by the PostgREST hint: "Perhaps you meant to
-- call the function public.save_meeting_decision(p_decision_text, p_meeting_id,
-- p_rationale)". src/lib/businessOS.ts calls it with exactly those three names.
--
-- This file drops the ambiguous stale overload so the canonical signature is
-- the only candidate. It is additive and idempotent: dropping a function that
-- does not exist is a no-op, and the canonical definition is untouched — this
-- file never re-creates it. 20260824200000_meeting_lifecycle_compliance stays
-- the single source of truth for its body.
--
-- Deliberately NOT dropped: transition_demand's two overloads are BOTH
-- intentional and disambiguated by parameter name at every call site
-- ((p_entity, p_entity_id, p_to_status, p_lost_reason) for the demand chain vs
-- (p_entity_id, p_entity_type, p_new_status) for the entity chain). Removing
-- either would break a live caller.

do $$
begin
  -- Drop the stale 3-arg overload only, and only when the canonical 4-arg
  -- definition is present, so this can never leave the database with no
  -- save_meeting_decision at all if it is applied out of order.
  if exists (
    select 1 from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname = 'save_meeting_decision'
      and pg_get_function_identity_arguments(p.oid) =
          'p_meeting_id uuid, p_decision_text text, p_rationale text, p_status text'
  ) and exists (
    select 1 from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname = 'save_meeting_decision'
      and pg_get_function_identity_arguments(p.oid) =
          'p_meeting_id uuid, p_decision_text text, p_rationale text'
  ) then
    drop function public.save_meeting_decision(uuid, text, text);
  end if;
end;
$$;

-- Fail loudly rather than silently leaving an ambiguous callable. If the stale
-- overload survives (this file ran before the canonical definition existed),
-- the next replay of the chain drops it.
do $$
declare
  v_overloads int;
begin
  select count(*) into v_overloads
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public' and p.proname = 'save_meeting_decision';

  if v_overloads > 1 then
    raise warning
      'save_meeting_decision still has % overloads — an older definition may not have been replaced; re-run the chain',
      v_overloads;
  end if;
end;
$$;
