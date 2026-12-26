-- link_entities: make the relationship graph reachable from internal callers.
--
-- FOUND BY: tests/database/16_cross_module_journeys.sql. The journey test drove
-- a real DealWon through the event bus and asserted the cross-module edges it
-- must produce. It found zero edges. This was not a fixture problem.
--
-- THE DEFECT
-- link_entities carried the canonical tenant guard added by the Session-33
-- closure (zz_rpc_tenant_guards_closure.sql):
--
--     IF NOT EXISTS (SELECT 1 FROM public.get_current_staff() cs
--                    WHERE cs.business_id = p_business_id) THEN
--       RETURN;
--     END IF;
--
-- get_current_staff() resolves the caller through auth.uid(). That is exactly
-- right for a browser session and exactly wrong for an internal one: a
-- trigger, a cron job, an edge function running as the service role, or a
-- webhook has NO JWT, so auth.uid() is NULL and the guard returns early.
--
-- The only caller of link_entities is handler_derive_relationships, which runs
-- inside process_business_event() on the event bus. So the guard made the
-- relationship graph unreachable from the very path that builds it. MEASURED:
-- a service-role payment insert produced 0 edges; the same write with a JWT
-- present produced 1. The CRM -> Project -> Finance graph was silently empty
-- for every webhook- and cron-driven event, and nothing reported an error
-- because the guard RETURNS instead of raising.
--
-- THE FIX
-- Follow the pattern already established by zzzzzzzz_internal_writer_
-- reachability_guards.sql for save_meeting_decisions: a server-side session
-- with no JWT is authorized by design and is allowed through; a browser
-- session must still prove membership of the business it is writing to. This
-- closes the internal path without opening the client path.
--
-- WHY NOT "allow any caller with no JWT": in a SECURITY DEFINER body
-- current_user is always the owner, so no owner-based test can tell an
-- unauthenticated caller apart from a trigger. A blanket no-JWT allowance
-- would have let any caller write relationship rows into any business had the
-- grant not also been revoked. Both halves are needed: the revoke stops
-- unauthenticated callers from reaching the function, and the claims check
-- stops an authenticated non-member from writing across tenants.
--
-- WHY NOT restrict to pg_trigger_depth() > 0: that would fix the trigger path
-- but break the cron and edge-function path, which run at depth 0. The claims
-- setting is the discriminator instead, because it is absent for every
-- internal caller class rather than only for triggers.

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
  v_raw_claims text;
  v_legacy_sub text;
  v_legacy_role text;
  v_claim_sub uuid;
  v_claim_role text;
  v_trusted_internal boolean := false;
begin
  -- A genuinely absent identity is reserved for internal server-side callers.
  -- Supabase service-role requests carry a signed JWT too, so explicitly
  -- recognize its trusted role. All other populated claims/legacy settings
  -- must prove membership in the target business.
  v_raw_claims := current_setting('request.jwt.claims', true);
  v_legacy_sub := current_setting('request.jwt.claim.sub', true);
  v_legacy_role := current_setting('request.jwt.claim.role', true);

  if v_raw_claims is not null and v_raw_claims <> '' then
    begin
      v_claim_role := nullif((v_raw_claims::jsonb)->>'role', '');
      if v_claim_role = 'service_role' then
        v_trusted_internal := true;
      else
        v_claim_sub := nullif((v_raw_claims::jsonb)->>'sub', '')::uuid;
      end if;
    exception when others then
      -- Malformed JSON or a malformed subject is a client context, not an
      -- internal caller. Fail closed without attempting the insert.
      return;
    end;
  elsif v_legacy_role = 'service_role' then
    v_trusted_internal := true;
  elsif v_legacy_sub is not null and v_legacy_sub <> '' then
    begin
      v_claim_sub := v_legacy_sub::uuid;
    exception when others then
      return;
    end;
  end if;

  if not v_trusted_internal
     and (coalesce(v_raw_claims, '') <> '' or coalesce(v_legacy_sub, '') <> ''
          or coalesce(v_legacy_role, '') <> '')
     and (v_claim_sub is null or not exists (
       select 1
         from public.staff s
        where s.user_id = v_claim_sub
          and s.business_id = p_business_id
          and coalesce(s.is_active, true)
          and coalesce(s.active, true)
     )) then
    return;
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
  'Create or update a relationship edge in the context graph. Internal server-side callers (no JWT) are authorized by design; browser callers must be members of the target business.';

-- The only application caller is handler_derive_relationships(), a
-- SECURITY DEFINER event-bus handler. There is no frontend caller. Keep the
-- writer out of the browser RPC surface entirely: authenticated and anon must
-- not be able to invoke it directly. The explicit JWT membership guard above
-- remains defense-in-depth for any trusted server-side caller that carries
-- request claims.
revoke all on function public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  from public, anon, authenticated;
grant execute on function public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  to service_role;

do $verify$
declare
  v_oid regprocedure := 'public.link_entities(uuid,text,uuid,text,text,uuid,text,numeric,jsonb)'::regprocedure;
begin
  if has_function_privilege('authenticated', v_oid, 'EXECUTE') then
    raise exception 'authenticated must not have direct EXECUTE on link_entities';
  end if;
  if has_function_privilege('anon', v_oid, 'EXECUTE') then
    raise exception 'anon must not have direct EXECUTE on link_entities';
  end if;
  if not has_function_privilege('service_role', v_oid, 'EXECUTE') then
    raise exception 'service_role must retain EXECUTE on link_entities';
  end if;
end
$verify$;
