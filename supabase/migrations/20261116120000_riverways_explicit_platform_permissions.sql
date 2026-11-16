-- Explicit River Ways platform permissions, separate from tenant RBAC.
-- Existing is_riverways_admin() remains the legacy console-entry gate.
-- Sensitive surfaces must use has_riverways_permission() and fail closed.
-- Provisioning is service-role-only until the reviewed owner-governance UI exists.

create table if not exists public.riverways_platform_role_grants (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references auth.users(id) on delete restrict,
  role_key text not null check (role_key in (
    'platform_owner',
    'platform_admin',
    'security_admin',
    'support_operator',
    'finance_admin',
    'auditor'
  )),
  granted_by uuid,
  granted_at timestamptz not null default now(),
  revoked_by uuid,
  revoked_at timestamptz,
  reason text not null check (length(trim(reason)) between 8 and 1000),
  constraint riverways_platform_role_grant_state check (
    (revoked_at is null and revoked_by is null) or
    (revoked_at is not null)
  )
);

create unique index if not exists riverways_platform_role_one_active_grant
  on public.riverways_platform_role_grants(user_id, role_key)
  where revoked_at is null;

create table if not exists public.riverways_platform_role_audit (
  id bigint generated always as identity primary key,
  grant_id uuid not null,
  target_user_id uuid not null,
  role_key text not null,
  action text not null check (action in ('granted','revoked')),
  actor_user_id uuid,
  actor_role text not null,
  reason text not null,
  occurred_at timestamptz not null default now()
);

alter table public.riverways_platform_role_grants enable row level security;
alter table public.riverways_platform_role_audit enable row level security;

drop policy if exists riverways_platform_role_grants_no_client
  on public.riverways_platform_role_grants;
create policy riverways_platform_role_grants_no_client
  on public.riverways_platform_role_grants
  for all to anon, authenticated using (false) with check (false);

drop policy if exists riverways_platform_role_audit_no_client
  on public.riverways_platform_role_audit;
create policy riverways_platform_role_audit_no_client
  on public.riverways_platform_role_audit
  for all to anon, authenticated using (false) with check (false);

revoke all on public.riverways_platform_role_grants from public, anon, authenticated;
revoke all on public.riverways_platform_role_audit from public, anon, authenticated;
grant select, insert, update on public.riverways_platform_role_grants to service_role;
grant select, insert on public.riverways_platform_role_audit to service_role;
grant usage, select on sequence public.riverways_platform_role_audit_id_seq to service_role;

create or replace function public.has_riverways_permission(p_permission text)
returns boolean
language sql
security definer
set search_path = public, auth, pg_temp
as $$
  select
    coalesce(public.is_riverways_admin(), false)
    and exists (
      select 1
      from public.riverways_platform_role_grants g
      where g.user_id = auth.uid()
        and g.revoked_at is null
        and case p_permission
          when 'platform.governance' then g.role_key = 'platform_owner'
          when 'platform.operations.read' then g.role_key in ('platform_owner','platform_admin','auditor')
          when 'platform.accounts.manage' then g.role_key in ('platform_owner','platform_admin')
          when 'security.reports.read' then g.role_key in ('platform_owner','security_admin')
          when 'security.reports.manage' then g.role_key in ('platform_owner','security_admin')
          when 'security.audit.read' then g.role_key in ('platform_owner','security_admin','auditor')
          when 'support.cases.read' then g.role_key in ('platform_owner','platform_admin','support_operator')
          when 'finance.operations' then g.role_key in ('platform_owner','finance_admin')
          when 'platform.audit.read' then g.role_key in ('platform_owner','auditor')
          else false
        end
    );
$$;

revoke all on function public.has_riverways_permission(text) from public, anon;
grant execute on function public.has_riverways_permission(text) to authenticated;

create or replace function public.riverways_grant_platform_role(
  p_user_id uuid,
  p_role_key text,
  p_reason text,
  p_actor_user_id uuid
)
returns uuid
language plpgsql
security definer
set search_path = public, auth, pg_temp
as $$
declare
  v_grant_id uuid;
  v_email text;
begin
  if coalesce(auth.role(), '') <> 'service_role' then
    raise exception 'unauthorized' using errcode = '42501';
  end if;
  if p_role_key not in (
    'platform_owner','platform_admin','security_admin',
    'support_operator','finance_admin','auditor'
  ) then
    raise exception 'invalid platform role' using errcode = '22023';
  end if;
  if p_reason is null or length(trim(p_reason)) < 8 or length(p_reason) > 1000 then
    raise exception 'grant reason is required' using errcode = '22023';
  end if;
  -- Lock the actor's authority row so a concurrent revocation cannot
  -- race past this authorization check and permit a stale owner action.
  perform 1 from public.riverways_platform_role_grants
   where user_id = p_actor_user_id and role_key = 'platform_owner'
     and revoked_at is null
   for update;
  if not found then
    raise exception 'actor must hold an active platform_owner grant' using errcode = '42501';
  end if;
  -- Lock both identity and allowlist rows against concurrent email changes
  -- or allowlist removal until the grant and its audit row are committed.
  select lower(u.email) into v_email
  from auth.users u
  join public.riverways_admins a on lower(a.email) = lower(u.email)
  where u.id = p_actor_user_id
  for share of u, a;
  if not found then
    raise exception 'actor must remain an explicitly allowlisted River Ways operator'
      using errcode = '42501';
  end if;

  -- The target must remain allowlisted for the duration of this transaction too.
  select lower(u.email) into v_email
  from auth.users u
  join public.riverways_admins a on lower(a.email) = lower(u.email)
  where u.id = p_user_id
  for share of u, a;
  if not found then
    raise exception 'target must already be an explicitly allowlisted River Ways operator'
      using errcode = '42501';
  end if;

  insert into public.riverways_platform_role_grants
    (user_id, role_key, granted_by, reason)
  values (p_user_id, p_role_key, p_actor_user_id, trim(p_reason))
  returning id into v_grant_id;

  insert into public.riverways_platform_role_audit
    (grant_id, target_user_id, role_key, action, actor_user_id, actor_role, reason)
  values
    (v_grant_id, p_user_id, p_role_key, 'granted', p_actor_user_id,
     'platform_owner', trim(p_reason));

  return v_grant_id;
end;
$$;

create or replace function public.riverways_revoke_platform_role(
  p_user_id uuid,
  p_role_key text,
  p_reason text,
  p_actor_user_id uuid
)
returns boolean
language plpgsql
security definer
set search_path = public, auth, pg_temp
as $$
declare
  v_grant_id uuid;
  v_actor_email text;
begin
  if coalesce(auth.role(), '') <> 'service_role' then
    raise exception 'unauthorized' using errcode = '42501';
  end if;
  if p_role_key not in (
    'platform_owner','platform_admin','security_admin',
    'support_operator','finance_admin','auditor'
  ) then
    raise exception 'invalid platform role' using errcode = '22023';
  end if;
  if p_reason is null or length(trim(p_reason)) < 8 or length(p_reason) > 1000 then
    raise exception 'revocation reason is required' using errcode = '22023';
  end if;
  if p_role_key = 'platform_owner' then
    -- Lock all owner grants in a stable order before locking/checking the actor.
    -- This serializes concurrent owner revocations without lock-order inversion.
    perform 1 from public.riverways_platform_role_grants
     where role_key = 'platform_owner' and revoked_at is null
     order by user_id, id
     for update;
  end if;
  -- Lock the actor's authority row so a concurrent revocation cannot
  -- race past this authorization check and permit a stale owner action.
  perform 1 from public.riverways_platform_role_grants
   where user_id = p_actor_user_id and role_key = 'platform_owner'
     and revoked_at is null
   for update;
  if not found then
    raise exception 'actor must hold an active platform_owner grant' using errcode = '42501';
  end if;
  -- Keep the actor identity and allowlist entry stable through revocation.
  select lower(u.email) into v_actor_email
  from auth.users u
  join public.riverways_admins a on lower(a.email) = lower(u.email)
  where u.id = p_actor_user_id
  for share of u, a;
  if not found then
    raise exception 'actor must remain an explicitly allowlisted River Ways operator'
      using errcode = '42501';
  end if;

  if p_role_key = 'platform_owner' then
    if (select count(*) from public.riverways_platform_role_grants
        where role_key = 'platform_owner' and revoked_at is null) <= 1
       and exists (select 1 from public.riverways_platform_role_grants
                   where user_id = p_user_id and role_key = 'platform_owner'
                     and revoked_at is null) then
      raise exception 'cannot revoke the last active platform owner'
        using errcode = '23514';
    end if;
  end if;

  update public.riverways_platform_role_grants
     set revoked_at = now(), revoked_by = p_actor_user_id
   where user_id = p_user_id and role_key = p_role_key
     and revoked_at is null
  returning id into v_grant_id;

  if v_grant_id is null then return false; end if;

  insert into public.riverways_platform_role_audit
    (grant_id, target_user_id, role_key, action, actor_user_id, actor_role, reason)
  values
    (v_grant_id, p_user_id, p_role_key, 'revoked', p_actor_user_id,
     'platform_owner', trim(p_reason));

  return true;
end;
$$;

revoke all on function public.riverways_grant_platform_role(uuid,text,text,uuid) from public, anon, authenticated;
revoke all on function public.riverways_revoke_platform_role(uuid,text,text,uuid) from public, anon, authenticated;
grant execute on function public.riverways_grant_platform_role(uuid,text,text,uuid) to service_role;
grant execute on function public.riverways_revoke_platform_role(uuid,text,text,uuid) to service_role;

comment on table public.riverways_platform_role_grants is
  'Explicit River Ways platform grants. Separate from tenant roles and account-type labels; no client table access.';
comment on table public.riverways_platform_role_audit is
  'Append-only audit history for service-role-mediated platform grant/revoke operations.';
comment on function public.has_riverways_permission(text) is
  'Fail-closed platform permission check. Sensitive RPCs must call this instead of relying on tenant RBAC or the broad console-entry gate.';
