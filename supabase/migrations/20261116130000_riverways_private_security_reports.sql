-- Private vulnerability intake and least-privilege report queue.
-- Depends on riverways_platform_role_grants + has_riverways_permission from PR #749.

create table if not exists public.riverways_security_reports (
  id uuid primary key default gen_random_uuid(),
  reporter_name text not null check (length(trim(reporter_name)) between 1 and 120),
  reporter_email text not null check (length(trim(reporter_email)) between 3 and 254),
  category text not null check (category in ('account_security','data_exposure','authorization','availability','other')),
  title text not null check (length(trim(title)) between 8 and 180),
  description text not null check (length(trim(description)) between 30 and 12000),
  affected_url text null check (affected_url is null or length(affected_url) <= 2048),
  reproduction_steps text null check (reproduction_steps is null or length(reproduction_steps) <= 6000),
  status text not null default 'submitted' check (status in ('submitted','triaged','investigating','resolved','closed','needs_reporter')),
  severity text not null default 'untriaged' check (severity in ('untriaged','low','medium','high','critical')),
  assigned_to uuid null references auth.users(id) on delete set null,
  notification_state text not null default 'pending' check (notification_state in ('pending','created','failed')),
  notified_at timestamptz null,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  resolved_at timestamptz null
);

create index if not exists riverways_security_reports_queue_idx
  on public.riverways_security_reports(status, created_at desc);
create index if not exists riverways_security_reports_assignee_idx
  on public.riverways_security_reports(assigned_to, status)
  where assigned_to is not null;

create table if not exists public.riverways_security_report_actions (
  id bigint generated always as identity primary key,
  report_id uuid not null references public.riverways_security_reports(id) on delete restrict,
  actor_user_id uuid not null references auth.users(id) on delete restrict,
  action text not null check (action in ('status_changed','severity_changed','assigned','unassigned')),
  before_value text,
  after_value text,
  reason text not null check (length(trim(reason)) between 4 and 500),
  occurred_at timestamptz not null default now()
);

alter table public.riverways_security_reports enable row level security;
alter table public.riverways_security_report_actions enable row level security;

drop policy if exists riverways_security_reports_no_client on public.riverways_security_reports;
create policy riverways_security_reports_no_client on public.riverways_security_reports
  for all to anon, authenticated using (false) with check (false);
drop policy if exists riverways_security_report_actions_no_client on public.riverways_security_report_actions;
create policy riverways_security_report_actions_no_client on public.riverways_security_report_actions
  for all to anon, authenticated using (false) with check (false);

revoke all on public.riverways_security_reports from public, anon, authenticated;
revoke all on public.riverways_security_report_actions from public, anon, authenticated;
grant select, insert, update on public.riverways_security_reports to service_role;
grant select, insert on public.riverways_security_report_actions to service_role;
grant usage, select on sequence public.riverways_security_report_actions_id_seq to service_role;

create or replace function public.riverways_list_security_reports(p_limit integer default 50)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, auth, pg_temp
as $$
declare
  v_result jsonb;
begin
  if not public.has_riverways_permission('security.reports.read') then
    raise exception 'unauthorized' using errcode = '42501';
  end if;
  if p_limit is null or p_limit < 1 or p_limit > 100 then
    raise exception 'invalid limit' using errcode = '22023';
  end if;
  select coalesce(jsonb_agg(to_jsonb(q) order by q.created_at desc), '[]'::jsonb)
    into v_result
  from (
    select id, reporter_name, reporter_email, category, title, description,
           affected_url, reproduction_steps, status, severity, assigned_to,
           notification_state, notified_at, created_at, updated_at, resolved_at
    from public.riverways_security_reports
    order by created_at desc
    limit p_limit
  ) q;
  return v_result;
end;
$$;

create or replace function public.riverways_list_security_report_assignees()
returns jsonb
language plpgsql
stable
security definer
set search_path = public, auth, pg_temp
as $$
declare v_result jsonb;
begin
  if not public.has_riverways_permission('security.reports.read') then
    raise exception 'unauthorized' using errcode = '42501';
  end if;
  select coalesce(jsonb_agg(jsonb_build_object('user_id',u.id,'email',u.email) order by lower(u.email)), '[]'::jsonb)
    into v_result
  from (
    select distinct g.user_id
    from public.riverways_platform_role_grants g
    where g.revoked_at is null and g.role_key in ('platform_owner','security_admin')
  ) active
  join auth.users u on u.id = active.user_id
  join public.riverways_admins a on lower(a.email) = lower(u.email);
  return v_result;
end;
$$;

create or replace function public.riverways_update_security_report(
  p_report_id uuid,
  p_status text,
  p_severity text,
  p_assigned_to uuid,
  p_reason text
)
returns boolean
language plpgsql
security definer
set search_path = public, auth, pg_temp
as $$
declare
  v_old public.riverways_security_reports%rowtype;
  v_actor uuid := auth.uid();
begin
  if not public.has_riverways_permission('security.reports.manage') then
    raise exception 'unauthorized' using errcode = '42501';
  end if;
  if p_reason is null or length(trim(p_reason)) < 4 or length(p_reason) > 500 then
    raise exception 'reason is required' using errcode = '22023';
  end if;
  if p_status is not null and p_status not in ('submitted','triaged','investigating','resolved','closed','needs_reporter') then
    raise exception 'invalid status' using errcode = '22023';
  end if;
  if p_severity is not null and p_severity not in ('untriaged','low','medium','high','critical') then
    raise exception 'invalid severity' using errcode = '22023';
  end if;
  if p_assigned_to is not null then
    -- Hold the grant, identity, and allowlist rows through the report update.
    -- A concurrent role revocation or allowlist/email change must serialize
    -- before this assignment is accepted.
    perform 1
    from public.riverways_platform_role_grants g
    join auth.users u on u.id = g.user_id
    join public.riverways_admins a on lower(a.email) = lower(u.email)
    where g.user_id = p_assigned_to
      and g.revoked_at is null
      and g.role_key in ('platform_owner','security_admin')
    for share of g, u, a;
    if not found then
      raise exception 'assignee must be an active security operator' using errcode = '42501';
    end if;
  end if;

  select * into v_old from public.riverways_security_reports
    where id = p_report_id for update;
  if not found then return false; end if;

  if p_status is not null and p_status is distinct from v_old.status then
    insert into public.riverways_security_report_actions(report_id,actor_user_id,action,before_value,after_value,reason)
    values (p_report_id,v_actor,'status_changed',v_old.status,p_status,trim(p_reason));
  end if;
  if p_severity is not null and p_severity is distinct from v_old.severity then
    insert into public.riverways_security_report_actions(report_id,actor_user_id,action,before_value,after_value,reason)
    values (p_report_id,v_actor,'severity_changed',v_old.severity,p_severity,trim(p_reason));
  end if;
  if p_assigned_to is distinct from v_old.assigned_to then
    insert into public.riverways_security_report_actions(report_id,actor_user_id,action,before_value,after_value,reason)
    values (p_report_id,v_actor,case when p_assigned_to is null then 'unassigned' else 'assigned' end,
      coalesce(v_old.assigned_to::text,''),coalesce(p_assigned_to::text,''),trim(p_reason));
  end if;

  update public.riverways_security_reports
     set status = coalesce(p_status,status),
         severity = coalesce(p_severity,severity),
         assigned_to = p_assigned_to,
         updated_at = now(),
         resolved_at = case
           when coalesce(p_status,status) in ('resolved','closed') then coalesce(resolved_at,now())
           else null
         end
   where id = p_report_id;
  return true;
end;
$$;

create or replace function public.riverways_security_report_history(p_report_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public, auth, pg_temp
as $$
declare v_result jsonb;
begin
  if not public.has_riverways_permission('security.reports.read') then
    raise exception 'unauthorized' using errcode = '42501';
  end if;
  select coalesce(jsonb_agg(to_jsonb(a) order by a.occurred_at desc), '[]'::jsonb)
    into v_result
  from (
    select id, actor_user_id, action, before_value, after_value, reason, occurred_at
    from public.riverways_security_report_actions
    where report_id = p_report_id
    order by occurred_at desc
    limit 200
  ) a;
  return v_result;
end;
$$;


-- Service-role-only recipient resolver. Role grants are not sufficient by
-- themselves: the target must remain on the current River Ways allowlist.
create or replace function public.riverways_security_report_notification_recipients()
returns table(user_id uuid)
language sql
stable
security definer
set search_path = public, auth, pg_temp
as $$
  select distinct g.user_id
  from public.riverways_platform_role_grants g
  join auth.users u on u.id = g.user_id
  join public.riverways_admins a on lower(a.email) = lower(u.email)
  where g.revoked_at is null
    and g.role_key in ('platform_owner','security_admin');
$$;

revoke all on function public.riverways_security_report_notification_recipients() from public, anon, authenticated;
grant execute on function public.riverways_security_report_notification_recipients() to service_role;


-- Insert a narrowly-scoped alert. Revalidate the recipient at insert time so a
-- role revocation/allowlist removal between recipient lookup and insert wins.
create or replace function public.riverways_create_security_report_notification(
  p_user_id uuid,
  p_report_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = public, auth, pg_temp
as $$
declare
  v_notification_id uuid;
begin
  if p_user_id is null or p_report_id is null then
    raise exception 'recipient and report are required' using errcode = '22023';
  end if;

  -- Serialize notification creation against role revocation and allowlist
  -- or identity changes; stale recipient lookup results cannot authorize here.
  perform 1
  from public.riverways_platform_role_grants g
  join auth.users u on u.id = g.user_id
  join public.riverways_admins a on lower(a.email) = lower(u.email)
  where g.user_id = p_user_id
    and g.revoked_at is null
    and g.role_key in ('platform_owner','security_admin')
  for share of g, u, a;
  if not found then
    raise exception 'recipient is not an active security operator' using errcode = '42501';
  end if;

  if not exists (
    select 1 from public.riverways_security_reports r where r.id = p_report_id
  ) then
    raise exception 'security report not found' using errcode = 'P0002';
  end if;

  insert into public.notifications (
    id, user_id, type, title, body, data, priority
  ) values (
    gen_random_uuid(),
    p_user_id,
    'system',
    'New confidential security report',
    'A vulnerability report is waiting in the restricted River Ways security queue.',
    jsonb_build_object('report_id', p_report_id, 'action_url', '/riverways-admin?tab=security'),
    'high'
  )
  returning id into v_notification_id;

  return v_notification_id;
end;
$$;

revoke all on function public.riverways_create_security_report_notification(uuid,uuid) from public, anon, authenticated;
grant execute on function public.riverways_create_security_report_notification(uuid,uuid) to service_role;

revoke all on function public.riverways_list_security_reports(integer) from public, anon;
revoke all on function public.riverways_update_security_report(uuid,text,text,uuid,text) from public, anon;
revoke all on function public.riverways_list_security_report_assignees() from public, anon;
revoke all on function public.riverways_security_report_history(uuid) from public, anon;
grant execute on function public.riverways_list_security_reports(integer) to authenticated;
grant execute on function public.riverways_update_security_report(uuid,text,text,uuid,text) to authenticated;
grant execute on function public.riverways_list_security_report_assignees() to authenticated;
grant execute on function public.riverways_security_report_history(uuid) to authenticated;

comment on table public.riverways_security_reports is
  'Confidential vulnerability reports. No direct client access; security permission RPCs only.';
comment on table public.riverways_security_report_actions is
  'Private, append-only report workflow history. No direct client access.';
