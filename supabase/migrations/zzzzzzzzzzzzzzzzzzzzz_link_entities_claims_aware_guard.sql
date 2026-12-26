-- ===========================================================================
-- link_entities: restore the deliberate claims-aware authorization guard
-- ===========================================================================
--
-- WHY THIS FILE EXISTS
-- zzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_closure.sql injects a RAISING
-- guard into every SECURITY DEFINER plpgsql function that takes p_business_id
-- and whose body does not mention assert_business_access / is_business_member /
-- auth.uid(). link_entities implements a DIFFERENT, deliberate model and
-- detects a browser session through current_setting('request.jwt.claims'), so
-- it matched the injector and was overwritten with
--   PERFORM public.assert_business_access(p_business_id);
--
-- Consequences of that overwrite:
--   * internal no-JWT writers (event-bus handlers, cron, edge functions) were
--     refused, so the CRM -> graph -> Finance chain could not be built;
--   * a non-member browser call raised 42501 instead of writing nothing, which
--     is not the documented contract (tests/database/16_cross_module_journeys.sql
--     journey 8).
--
-- THE CONTRACT RESTORED HERE (two caller classes, unchanged)
--   no claims at all                -> internal  -> allowed by design
--   claims with role=service_role   -> internal  -> allowed
--   claims with a subject (sub)     -> browser   -> must be a member
--   claims present but unverifiable -> refused   -> NEVER treated as internal
--
-- "Unverifiable" covers unparseable claims and claims carrying neither a
-- subject nor the service_role role. An authorization context that cannot be
-- verified must never be upgraded to internal trust, which is why an empty or
-- malformed claims setting is refused rather than allowed.
--
-- The injector itself is corrected in the closure migration: link_entities is
-- excluded there BY NAME (not by matching 'request.jwt.claims', which would let
-- any future function escape the injector merely by mentioning the setting) and
-- the exclusion is asserted there. This file repairs databases where the
-- injector already ran, and is idempotent on a database where it never did.
-- ===========================================================================

create or replace function public.link_entities(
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
returns void
language plpgsql
security definer
set search_path = public, pg_temp
as $fn$
declare
  v_claims_raw text;
  v_claims     jsonb;
  v_subject    text;
  v_role       text;
begin
  v_claims_raw := nullif(current_setting('request.jwt.claims', true), '');

  if v_claims_raw is null then
    -- No authorization context at all: triggers, cron, direct SQL. These
    -- callers are already inside the database trust boundary.
    null;
  else
    begin
      v_claims := v_claims_raw::jsonb;
    exception when others then
      -- An unparseable context proves nothing about the caller.
      return;
    end;

    v_subject := v_claims ->> 'sub';
    v_role    := v_claims ->> 'role';

    if v_subject is not null then
      -- Browser session: must be a member of the target business.
      if not exists (
        select 1 from public.get_current_staff() cs
        where cs.business_id = p_business_id
      ) then
        return;
      end if;
    elsif v_role is distinct from 'service_role' then
      -- Claims present, but neither a subject nor a trusted server role:
      -- we cannot establish who is calling, so refuse rather than allow.
      return;
    end if;
  end if;

  insert into public.entity_relationships (
    business_id, source_type, source_id,
    relationship, target_type, target_id,
    origin, confidence, metadata
  )
  values (
    p_business_id, p_source_type, p_source_id,
    p_relationship, p_target_type, p_target_id,
    p_origin, p_confidence, p_metadata
  )
  on conflict (business_id, source_type, source_id, relationship, target_type, target_id)
  do update set
    metadata = excluded.metadata,
    confidence = coalesce(excluded.confidence, entity_relationships.confidence);
end;
$fn$;

comment on function public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb) is
  'Create or update a relationship edge in the context graph. Internal server-side callers (no JWT, or service_role) are authorized by design; browser callers must be members of the target business.';

-- Preserve the execution boundary: no client-facing anon path, and no PUBLIC.
revoke all on function public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  from public, anon;
grant execute on function public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  to authenticated, service_role;

-- ---------------------------------------------------------------------------
-- Assertions: this file must never leave a weaker guard behind.
-- ---------------------------------------------------------------------------
do $assert$
declare
  v_sig  regprocedure := 'public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)'::regprocedure;
  v_src  text;
begin
  select prosrc into v_src from pg_proc where oid = v_sig;

  if v_src is null then
    raise exception 'link_entities guard restore failed: function missing';
  end if;

  -- The raising guard must not be present: it refuses internal writers.
  if v_src ~* 'assert_business_access' then
    raise exception 'link_entities guard restore failed: raising guard is still injected';
  end if;

  -- Claims are read, AND membership is resolved. Presence of one without the
  -- other is not authorization.
  if v_src !~* 'request\.jwt\.claims' then
    raise exception 'link_entities guard restore failed: claims are no longer inspected';
  end if;
  if v_src !~* 'get_current_staff' then
    raise exception 'link_entities guard restore failed: membership is no longer resolved';
  end if;

  -- Unverifiable contexts must be refused, not allowed.
  if v_src !~* 'is distinct from ''service_role''' then
    raise exception 'link_entities guard restore failed: service_role trust is not distinguished';
  end if;

  if (select prosecdef from pg_proc where oid = v_sig) is not true then
    raise exception 'link_entities guard restore failed: no longer SECURITY DEFINER';
  end if;

  if has_function_privilege('anon', v_sig, 'EXECUTE')
     or has_function_privilege('public', v_sig, 'EXECUTE') then
    raise exception 'link_entities guard restore failed: anon/PUBLIC can execute';
  end if;

  if not has_function_privilege('authenticated', v_sig, 'EXECUTE') then
    raise exception 'link_entities guard restore failed: authenticated lost EXECUTE';
  end if;

  raise notice 'link_entities: claims-aware guard restored and asserted';
end
$assert$;
