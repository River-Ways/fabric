-- Deliver staff invitations through the canonical transactional email rail.
--
-- The invitation token is a bearer credential. It must never be visible in
-- the member-readable email_events ledger. Only the inviter who created a
-- still-pending invitation may enqueue its email; the server derives recipient,
-- business and inviter identity from the invitation row.

-- The original invites policy included an unconditional OR TRUE, which
-- exposed every pending invitation bearer token to every authenticated user.
-- Pending invitation rows are now visible only to active business roles that
-- are allowed to manage invitations. Token-based acceptance remains RPC-only.
drop policy if exists "Invites viewable by token or business" on public.invites;
drop policy if exists invites_manager_read on public.invites;
create policy invites_manager_read on public.invites
  for select to authenticated
  using (
    exists (
      select 1
      from public.get_current_staff() cs
      where cs.business_id = invites.business_id
        and cs.role in ('owner', 'admin', 'manager')
    )
  );

revoke all on public.invites from anon;
grant select on public.invites to authenticated;

drop policy if exists email_events_member_read on public.email_events;
create policy email_events_member_read on public.email_events
  for select to authenticated
  using (
    template <> 'invite'
    and business_id in (select business_id from public.get_current_staff())
  );

create or replace function public.list_pending_invites(p_business_id uuid)
returns table (
  id uuid,
  email text,
  role text,
  expires_at timestamptz,
  created_at timestamptz
)
language plpgsql
security definer
set search_path = public, pg_temp
as $fn$
begin
  if auth.uid() is null or not exists (
    select 1
    from public.get_current_staff() cs
    where cs.business_id = p_business_id
      and cs.role in ('owner', 'admin', 'manager')
  ) then
    raise exception 'Not authorized to view pending invitations.' using errcode = '42501';
  end if;

  return query
  select i.id, i.email, i.role, i.expires_at, i.created_at
  from public.invites i
  where i.business_id = p_business_id
    and i.used = false
    and (i.expires_at is null or i.expires_at > now())
  order by i.created_at desc;
end;
$fn$;

create or replace function public.get_invite_join_url(p_invite_id uuid)
returns text
language plpgsql
security definer
set search_path = public, pg_temp
as $fn$
declare
  v_token text;
begin
  if auth.uid() is null then
    raise exception 'Not authorized to retrieve this invitation link.' using errcode = '42501';
  end if;

  select i.token into v_token
  from public.invites i
  where i.id = p_invite_id
    and i.used = false
    and (i.expires_at is null or i.expires_at > now())
    and exists (
      select 1
      from public.get_current_staff() cs
      where cs.business_id = i.business_id
        and cs.role in ('owner', 'admin', 'manager')
    )
  limit 1;

  if v_token is null then
    raise exception 'Invitation is unavailable or access is denied.' using errcode = '42501';
  end if;

  return '/join/' || v_token;
end;
$fn$;

revoke all on function public.list_pending_invites(uuid) from public, anon;
grant execute on function public.list_pending_invites(uuid) to authenticated;
revoke all on function public.get_invite_join_url(uuid) from public, anon;
grant execute on function public.get_invite_join_url(uuid) to authenticated;

create or replace function public.queue_invite_email(p_token text)
returns uuid
language plpgsql
security definer
set search_path = public, auth, pg_temp
as $fn$
declare
  v_invite public.invites%rowtype;
  v_inviter public.staff%rowtype;
  v_business_name text;
  v_event_id uuid;
  v_app_url text;
begin
  if auth.uid() is null or p_token is null or length(p_token) < 32 then
    raise exception 'Not authorized to queue this invitation.' using errcode = '42501';
  end if;

  -- Resolve the inviter through this exact invite row rather than picking
  -- an arbitrary staff row for users who belong to multiple workspaces.
  select s.* into v_inviter
  from public.invites i
  join public.staff s
    on s.id = i.created_by
   and s.business_id = i.business_id
  where i.token = p_token
    and i.used = false
    and (i.expires_at is null or i.expires_at > now())
    and s.user_id = auth.uid()
    and s.role in ('owner', 'admin', 'manager')
    and coalesce(s.is_active, s.active, true)
  limit 1;

  if not found then
    raise exception 'Invitation is unavailable or was not created by this user.' using errcode = '42501';
  end if;

  select i.* into v_invite
  from public.invites i
  where i.token = p_token
    and i.created_by = v_inviter.id
    and i.business_id = v_inviter.business_id
    and i.used = false
    and (i.expires_at is null or i.expires_at > now())
  limit 1;

  if not found then
    raise exception 'Invitation is unavailable or was not created by this user.' using errcode = '42501';
  end if;

  select b.name into v_business_name
  from public.businesses b
  where b.id = v_invite.business_id;

  if nullif(trim(v_business_name), '') is null then
    raise exception 'The business associated with this invitation is unavailable.';
  end if;

  v_app_url := coalesce(
    nullif(current_setting('app.avenize_app_url', true), ''),
    'https://app.avenize.com'
  );

  -- The invite URL exists only in the service-role-readable event payload.
  -- email_events_member_read explicitly excludes invite-template rows.
  v_event_id := public.queue_email(
    v_invite.business_id,
    'invite',
    lower(trim(v_invite.email)),
    jsonb_build_object(
      'inviter_name', coalesce(nullif(trim(v_inviter.name), ''), 'Your Avenize teammate'),
      'business_name', v_business_name,
      'invite_id', v_invite.id
    ),
    v_inviter.user_id
  );

  if v_event_id is null then
    raise exception 'The invitation email could not be queued.';
  end if;

  return v_event_id;
end;
$fn$;

revoke all on function public.queue_invite_email(text) from public, anon;
grant execute on function public.queue_invite_email(text) to authenticated;

comment on function public.queue_invite_email(text) is
  'Queue an invitation email only for a pending invite created by the authenticated inviter. Bearer-token payload is hidden from member-readable email_events.';
