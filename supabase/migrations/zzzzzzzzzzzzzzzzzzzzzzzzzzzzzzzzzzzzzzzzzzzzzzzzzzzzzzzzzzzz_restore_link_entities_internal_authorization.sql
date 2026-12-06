-- Restore the relationship graph's trusted internal writer path after the
-- generic tenant RPC authorization closure injected assert_business_access()
-- into link_entities. That helper requires auth.uid(), which is absent for
-- event-bus, cron, trigger and service-role dispatches.
--
-- The authenticated browser path remains membership-checked. Anonymous and
-- PUBLIC execution remain revoked. This migration is deliberately ordered
-- after the repository's 50-character-z terminal migration so no earlier
-- generic closure can overwrite the internal-caller guard again.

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
  v_has_claims boolean;
begin
  -- Trusted server-side callers (event bus, cron, triggers and service-role
  -- functions) do not carry a user subject. Browser sessions do, and must
  -- prove membership before they can create an edge for this business.
  v_has_claims :=
    (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb->>'sub')
    is not null;

  if v_has_claims then
    if not exists (
      select 1
      from public.get_current_staff() cs
      where cs.business_id = p_business_id
    ) then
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
  'Create or update a relationship edge. Trusted server-side callers without a user subject are allowed; authenticated browser callers must belong to the target business.';

revoke all on function public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  from public, anon;
grant execute on function public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  to authenticated, service_role;
