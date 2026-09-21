-- Mass-assignment closure for the organization and announcement surfaces.
--
-- These pages write with object spreads (`update(data)` / `insert({...data})`),
-- so without a boundary a crafted request could rewrite `id`, move a row into
-- another `business_id`, resurrect a soft-deleted row through `is_active`,
-- forge `author_id` / `status`, or inflate a view counter.
--
-- Boundary applied here:
--   1. Ownership is derived server-side on insert, so legitimate inserts keep
--      working even though clients may no longer name those columns.
--   2. Client table-level write privileges are replaced with an explicit
--      column allowlist. PostgreSQL grants are additive at table level, so the
--      table-wide grant is revoked first and only editable columns are granted
--      back — otherwise the revoke would be silently ineffective.
--   3. The view counter has a single server-side writer.
--
-- Tenant ownership itself remains enforced by table RLS.

-- ---------------------------------------------------------------------------
-- Server-authoritative ownership on insert
-- ---------------------------------------------------------------------------

create or replace function public.enforce_tenant_insert_ownership()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_business_id uuid;
  v_staff_id uuid;
begin
  select cs.business_id, cs.id into v_business_id, v_staff_id
  from public.get_current_staff() cs
  limit 1;

  if v_business_id is null then
    raise exception 'No active business membership for this session.' using errcode = '42501';
  end if;

  new.business_id := v_business_id;

  if tg_table_name = 'announcements' then
    new.author_id := v_staff_id;
    new.status := 'active';
    new.view_count := 0;
  elsif tg_table_name in ('departments', 'teams') then
    new.is_active := true;
  end if;

  return new;
end;
$$;

revoke all on function public.enforce_tenant_insert_ownership() from public, anon, authenticated;

drop trigger if exists departments_tenant_insert_ownership on public.departments;
create trigger departments_tenant_insert_ownership
before insert on public.departments
for each row execute function public.enforce_tenant_insert_ownership();

drop trigger if exists teams_tenant_insert_ownership on public.teams;
create trigger teams_tenant_insert_ownership
before insert on public.teams
for each row execute function public.enforce_tenant_insert_ownership();

drop trigger if exists announcements_tenant_insert_ownership on public.announcements;
create trigger announcements_tenant_insert_ownership
before insert on public.announcements
for each row execute function public.enforce_tenant_insert_ownership();

-- ---------------------------------------------------------------------------
-- View counter: one server-side writer
--
-- The counter is read by the page but must not be writable by a client, so it
-- is added here (it was referenced but never created) with client access closed
-- off at the column level.
-- ---------------------------------------------------------------------------

alter table public.announcements
  add column if not exists view_count integer not null default 0;

-- Read and written by the announcements UI but never created, so every
-- announcement insert/update was rejected for naming an unknown column.
alter table public.announcements
  add column if not exists is_dismissible boolean not null default true;

create or replace function public.record_announcement_view(p_announcement_id uuid)
returns integer
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_business_id uuid;
  v_staff_id uuid;
  v_view_count integer;
begin
  select cs.business_id, cs.id into v_business_id, v_staff_id
  from public.get_current_staff() cs
  limit 1;

  if v_business_id is null then
    raise exception 'No active business membership for this session.' using errcode = '42501';
  end if;

  if not exists (
    select 1 from public.announcements a
    where a.id = p_announcement_id and a.business_id = v_business_id
  ) then
    raise exception 'Announcement not found in your business.' using errcode = '42501';
  end if;

  insert into public.announcement_views (announcement_id, staff_id)
  values (p_announcement_id, v_staff_id)
  on conflict do nothing;

  if found then
    update public.announcements a
    set view_count = coalesce(a.view_count, 0) + 1
    where a.id = p_announcement_id
    returning a.view_count into v_view_count;
  else
    -- This member already viewed it, so the count must not grow again.
    select a.view_count into v_view_count
    from public.announcements a
    where a.id = p_announcement_id;
  end if;

  return v_view_count;
end;
$$;

revoke all on function public.record_announcement_view(uuid) from public, anon;
grant execute on function public.record_announcement_view(uuid) to authenticated;

-- ---------------------------------------------------------------------------
-- Client write allowlists
--
-- Column lists track the editable fields each page actually sends. Any column a
-- future client legitimately needs must be added here, which keeps the contract
-- explicit instead of relying on the implicit "all columns" table grant.
-- ---------------------------------------------------------------------------

REVOKE INSERT, UPDATE, DELETE ON TABLE public.departments FROM anon, authenticated;
GRANT INSERT (name, code, color, parent_id, description) ON TABLE public.departments TO authenticated;
GRANT UPDATE (name, code, color, parent_id, head_id, description) ON TABLE public.departments TO authenticated;

REVOKE INSERT, UPDATE, DELETE ON TABLE public.teams FROM anon, authenticated;
GRANT INSERT (name, code, color, department_id, description) ON TABLE public.teams TO authenticated;
GRANT UPDATE (name, code, color, department_id, lead_id, description) ON TABLE public.teams TO authenticated;

REVOKE INSERT, UPDATE, DELETE ON TABLE public.announcements FROM anon, authenticated;
GRANT INSERT (title, content, category, priority, target_audience, target_department_id,
              target_staff_ids, attachments, is_pinned, is_dismissible, expires_at, start_date, end_date)
  ON TABLE public.announcements TO authenticated;
GRANT UPDATE (title, content, category, priority, target_audience, target_department_id,
              target_staff_ids, attachments, is_pinned, is_dismissible, expires_at, start_date, end_date)
  ON TABLE public.announcements TO authenticated;
GRANT DELETE ON TABLE public.announcements TO authenticated;

comment on function public.enforce_tenant_insert_ownership() is
  'Security boundary: derives business_id/author_id/status from the session so client mass-assignment cannot forge ownership.';
comment on function public.record_announcement_view(uuid) is
  'Security boundary: the only writer of announcements.view_count, so the counter cannot be inflated by a client.';