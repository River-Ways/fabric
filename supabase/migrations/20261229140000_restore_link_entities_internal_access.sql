-- Restore the explicit caller-class authorization contract for link_entities.
--
-- The generic tenant-RPC closure later injected assert_business_access() into
-- this SECURITY DEFINER function. That generic guard is not suitable here:
-- link_entities already distinguishes internal server calls (no JWT subject)
-- from browser calls (JWT subject + business membership). The injected guard
-- incorrectly rejected the internal event-bus path and broke cross-module
-- relationship creation.
--
-- Keep the explicit guard here. Execution remains unavailable to PUBLIC/anon;
-- authenticated callers must prove membership, while service_role/internal
-- callers can execute without a browser JWT.

CREATE OR REPLACE FUNCTION public.link_entities(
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
  -- Server-side sessions (no JWT: triggers, cron, edge functions, webhooks)
  -- are authorized by design. A browser session — which always presents
  -- claims, even an empty set — must be a member of the target business.
  v_has_claims :=
    (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb->>'sub')
    is not null;

  if v_has_claims then
    if not exists (
      select 1 from public.get_current_staff() cs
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

COMMENT ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb) IS
  'Create or update a relationship edge. Internal service/event-bus callers without a JWT subject are allowed; browser callers require membership of the target business.';

REVOKE ALL ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.link_entities(uuid, text, uuid, text, text, uuid, text, numeric, jsonb)
  TO authenticated, service_role;
