-- Processes + person-to-person document sharing.
-- Reconcile the live workflows table and provide durable process-run history.

alter table public.workflows
  add column if not exists name text,
  add column if not exists description text,
  add column if not exists trigger_type text not null default 'manual',
  add column if not exists trigger_config jsonb not null default '{}'::jsonb,
  add column if not exists steps jsonb not null default '[]'::jsonb,
  add column if not exists is_active boolean not null default false,
  add column if not exists run_count integer not null default 0,
  add column if not exists last_run_at timestamptz,
  add column if not exists last_error text,
  add column if not exists created_by uuid references public.staff(id),
  add column if not exists owner_id uuid references public.staff(id),
  add column if not exists scope text not null default 'personal'
    check (scope in ('personal','team','company')),
  add column if not exists category text not null default 'custom'
    check (category in ('hr','sales','finance','operations','projects','onboarding','offboarding','custom')),
  add column if not exists version integer not null default 1,
  add column if not exists is_template boolean not null default false,
  add column if not exists template_key text,
  add column if not exists updated_at timestamptz not null default now();

alter table public.workflows alter column name set not null;

create table if not exists public.workflow_runs (
  id uuid primary key default gen_random_uuid(),
  workflow_id uuid not null references public.workflows(id) on delete cascade,
  status text not null default 'running' check (status in ('running','waiting','completed','failed','cancelled')),
  input_data jsonb not null default '{}'::jsonb,
  output_data jsonb not null default '{}'::jsonb,
  error_message text,
  started_at timestamptz not null default now(),
  completed_at timestamptz
);

alter table public.messages
  add column if not exists shared_document_id uuid references public.company_documents(id) on delete set null,
  add column if not exists shared_document_access text not null default 'view'
    check (shared_document_access in ('view','download','edit','sign','approve')),
  add column if not exists shared_document_expires_at timestamptz;

create index if not exists idx_workflows_business_active on public.workflows(business_id, is_active, created_at desc);
create index if not exists idx_workflows_business_owner on public.workflows(business_id, owner_id);
create index if not exists idx_workflow_runs_workflow_status on public.workflow_runs(workflow_id, status, started_at desc);
create index if not exists idx_messages_shared_document on public.messages(shared_document_id);

alter table public.workflow_runs enable row level security;

drop policy if exists "Admins can manage workflows" on public.workflows;
drop policy if exists avenize_business_member_access on public.workflows;
drop policy if exists "Business members can view workflows" on public.workflows;
create policy "Business members can view workflows"
  on public.workflows for select to authenticated
  using (business_id in (select business_id from public.staff where user_id = (select auth.uid()) and is_active = true));

drop policy if exists "Members can create workflows" on public.workflows;
create policy "Members can create workflows"
  on public.workflows for insert to authenticated
  with check (
    business_id in (select business_id from public.staff where user_id = (select auth.uid()) and is_active = true)
    and (created_by is null or created_by = (select id from public.staff where user_id = (select auth.uid()) and is_active = true))
  );

drop policy if exists "Owners can update their workflows" on public.workflows;
create policy "Owners can update their workflows"
  on public.workflows for update to authenticated
  using (
    business_id in (select business_id from public.staff where user_id = (select auth.uid()) and is_active = true)
    and (
      created_by = (select id from public.staff where user_id = (select auth.uid()) and is_active = true)
      or (select role from public.staff where user_id = (select auth.uid()) and is_active = true) in ('owner','admin')
    )
  )
  with check (business_id in (select business_id from public.staff where user_id = (select auth.uid()) and is_active = true));

drop policy if exists "Owners can delete their workflows" on public.workflows;
create policy "Owners can delete their workflows"
  on public.workflows for delete to authenticated
  using (
    business_id in (select business_id from public.staff where user_id = (select auth.uid()) and is_active = true)
    and (
      created_by = (select id from public.staff where user_id = (select auth.uid()) and is_active = true)
      or (select role from public.staff where user_id = (select auth.uid()) and is_active = true) in ('owner','admin')
    )
  );

drop policy if exists "Business members can view workflow runs" on public.workflow_runs;
create policy "Business members can view workflow runs"
  on public.workflow_runs for select to authenticated
  using (
    workflow_id in (select id from public.workflows where business_id in (
      select business_id from public.staff where user_id = (select auth.uid()) and is_active = true))
  );

drop policy if exists "Business members can create workflow runs" on public.workflow_runs;
create policy "Business members can create workflow runs"
  on public.workflow_runs for insert to authenticated
  with check (
    workflow_id in (select id from public.workflows where business_id in (
      select business_id from public.staff where user_id = (select auth.uid()) and is_active = true))
  );

drop policy if exists "Business members can update workflow runs" on public.workflow_runs;
create policy "Business members can update workflow runs"
  on public.workflow_runs for update to authenticated
  using (
    workflow_id in (select id from public.workflows where business_id in (
      select business_id from public.staff where user_id = (select auth.uid()) and is_active = true))
  )
  with check (
    workflow_id in (select id from public.workflows where business_id in (
      select business_id from public.staff where user_id = (select auth.uid()) and is_active = true))
  );

create or replace function public.is_channel_member(p_channel_id uuid)
returns boolean language sql security definer set search_path = public stable as $fn$
  select exists (
    select 1 from public.channel_members cm
    join public.staff s on s.id = cm.staff_id
    where cm.channel_id = p_channel_id and s.user_id = (select auth.uid()) and s.is_active = true
  );
$fn$;
revoke execute on function public.is_channel_member(uuid) from public, anon;
grant execute on function public.is_channel_member(uuid) to authenticated;

drop policy if exists "Channels visible to business" on public.channels;
drop policy if exists channels_select_business on public.channels;
drop policy if exists "Channels visible to members" on public.channels;
create policy "Channels visible to members"
  on public.channels for select to authenticated
  using (
    (type = 'public' and business_id in (select business_id from public.staff where user_id = (select auth.uid()) and is_active = true))
    or public.is_channel_member(id)
  );

drop policy if exists "Channel members join" on public.channel_members;
drop policy if exists channel_members_select on public.channel_members;
drop policy if exists "Members can join as themselves" on public.channel_members;
create policy "Members can join as themselves"
  on public.channel_members for insert to authenticated
  with check (staff_id = (select id from public.staff where user_id = (select auth.uid()) and is_active = true));

drop policy if exists "Channel creators can add members" on public.channel_members;
create policy "Channel creators can add members"
  on public.channel_members for insert to authenticated
  with check (
    channel_id in (select id from public.channels where created_by = (
      select id from public.staff where user_id = (select auth.uid()) and is_active = true))
  );

comment on column public.messages.shared_document_id is 'Company document shared into this conversation.';
comment on column public.messages.shared_document_access is 'Permission granted for the shared document within this message.';
comment on column public.messages.shared_document_expires_at is 'Optional expiry for the shared document permission.';

create or replace function public.create_direct_channel(p_other_staff_id uuid)
returns uuid language plpgsql security invoker as $$
declare
  v_me public.staff;
  v_other public.staff;
  v_name text;
  v_channel_id uuid;
begin
  select * into v_me from public.staff where user_id = (select auth.uid()) and is_active = true limit 1;
  if v_me.id is null then raise exception 'No active staff membership'; end if;
  select * into v_other from public.staff where id = p_other_staff_id and business_id = v_me.business_id and is_active = true;
  if v_other.id is null or v_other.id = v_me.id then raise exception 'Invalid direct-message recipient'; end if;
  v_name := 'dm:' || least(v_me.id::text, v_other.id::text) || ':' || greatest(v_me.id::text, v_other.id::text);
  select id into v_channel_id from public.channels where business_id = v_me.business_id and name = v_name limit 1;
  if v_channel_id is null then
    insert into public.channels (business_id, name, description, type, created_by)
    values (v_me.business_id, v_name, coalesce(v_other.full_name, v_other.name, 'Direct message'), 'direct', v_me.id)
    returning id into v_channel_id;
  end if;
  insert into public.channel_members (channel_id, staff_id, role) values (v_channel_id, v_me.id, 'owner')
    on conflict (channel_id, staff_id) do nothing;
  insert into public.channel_members (channel_id, staff_id, role) values (v_channel_id, v_other.id, 'member')
    on conflict (channel_id, staff_id) do nothing;
  return v_channel_id;
end;
$$;

revoke execute on function public.create_direct_channel(uuid) from public, anon;
grant execute on function public.create_direct_channel(uuid) to authenticated;
grant select, insert, update on public.workflow_runs to authenticated;
