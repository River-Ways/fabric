-- REVIEW-ONLY RPC ACCESS REMEDIATION.
-- Do not execute directly in production. Convert to a new Supabase CLI-generated
-- migration after review and authorization tests.
--
-- Live check on 4 Dec 2026:
-- has_function_privilege('authenticated', 'public.queue_email(uuid,text,text,jsonb,uuid)', 'EXECUTE') = false
-- has_function_privilege('service_role', 'public.queue_email(uuid,text,text,jsonb,uuid)', 'EXECUTE') = true
-- The onboarding browser client calls this RPC as authenticated, so welcome and
-- team-invite queue calls currently fail with permission denied before the
-- function body can return an event id.
--
-- This definition permits authenticated callers only when they have an active
-- staff membership in the requested business. Service-role callers remain
-- available for trusted server workflows. An authenticated caller cannot
-- spoof p_user_id or omit business_id.

create or replace function public.queue_email(
  p_business_id uuid,
  p_template text,
  p_recipient text,
  p_data jsonb default '{}'::jsonb,
  p_user_id uuid default null
)
returns uuid
language plpgsql
security definer
set search_path = public, extensions, auth, storage, pg_temp
as $function$
declare
  v_id uuid;
  v_subject text;
  v_actor_id uuid := auth.uid();
  v_jwt_role text := coalesce(auth.jwt() ->> 'role', '');
begin
  if p_recipient is null or position('@' in p_recipient) = 0 then
    return null;
  end if;

  if v_jwt_role = 'service_role' then
    v_actor_id := coalesce(p_user_id, v_actor_id);
  else
    if v_actor_id is null then
      raise exception 'Authentication required' using errcode = '42501';
    end if;
    if p_business_id is null then
      raise exception 'Business context required' using errcode = '42501';
    end if;
    if not exists (
      select 1
      from public.get_current_staff() cs
      where cs.business_id = p_business_id
    ) then
      raise exception 'Not authorized' using errcode = '42501';
    end if;
    -- Never trust a browser-supplied actor id.
    v_actor_id := auth.uid();
  end if;

  select subject
    into v_subject
  from public.transactional_email_templates
  where key = p_template
    and active;

  if v_subject is null then
    return null;
  end if;

  insert into public.email_events (
    business_id, user_id, template, recipient, subject, payload, status
  )
  values (
    p_business_id,
    v_actor_id,
    p_template,
    lower(trim(p_recipient)),
    v_subject,
    coalesce(p_data, '{}'::jsonb),
    'queued'
  )
  returning id into v_id;

  return v_id;
end;
$function$;

revoke all on function public.queue_email(uuid, text, text, jsonb, uuid) from public, anon, authenticated;
grant execute on function public.queue_email(uuid, text, text, jsonb, uuid) to authenticated, service_role;

-- Post-application verification:
select
  has_function_privilege('anon', 'public.queue_email(uuid,text,text,jsonb,uuid)', 'EXECUTE') as anon_can_execute,
  has_function_privilege('authenticated', 'public.queue_email(uuid,text,text,jsonb,uuid)', 'EXECUTE') as authenticated_can_execute,
  has_function_privilege('service_role', 'public.queue_email(uuid,text,text,jsonb,uuid)', 'EXECUTE') as service_role_can_execute;
