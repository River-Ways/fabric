-- Move River Ways account directory access off the broad legacy console gate.
-- Account labels remain metadata only and never grant tenant permissions.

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
          when 'platform.accounts.read' then g.role_key in ('platform_owner','platform_admin')
          when 'platform.errors.read' then g.role_key in ('platform_owner','platform_admin')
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

create or replace function public.riverways_admin_list_accounts(p_search text default null)
returns table (id uuid, email text, created_at timestamptz, account_type text)
language plpgsql security definer set search_path = public, pg_temp
as $
begin
  if not public.has_riverways_permission('platform.accounts.read') then return; end if;
  if length(coalesce(p_search, '')) > 120 then return; end if;
  return query
    select u.id, u.email, u.created_at, t.account_type
    from auth.users u
    left join public.riverways_account_types t on t.user_id = u.id
    where p_search is null or u.email ilike '%'||p_search||'%'
    order by u.created_at desc
    limit 200;
end $$;

create or replace function public.riverways_assign_account_type(p_user_id uuid, p_account_type text)
returns boolean
language plpgsql security definer set search_path = public, pg_temp
as $$
begin
  if not public.has_riverways_permission('platform.accounts.manage') then return false; end if;
  if p_account_type not in ('owner','admin','manager','staff','sales','marketing','finance','operations','viewer') then
    return false;
  end if;
  insert into public.riverways_account_types (user_id, account_type, assigned_by, updated_at)
  values (p_user_id, p_account_type, auth.uid(), now())
  on conflict (user_id) do update set
    account_type = excluded.account_type,
    assigned_by = excluded.assigned_by,
    updated_at = now();
  perform public.emit_platform_activity(
    'security.permission_changed', 'accounts', null, 'completed', 'warn', 'web-app', null,
    jsonb_build_object('target_user', p_user_id, 'account_type', p_account_type));
  return true;
end $$;

-- Sensitive SECURITY DEFINER RPCs must never inherit PUBLIC/anon execution.
REVOKE ALL ON FUNCTION public.riverways_admin_list_accounts(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.riverways_admin_list_accounts(text) TO authenticated, service_role;
REVOKE ALL ON FUNCTION public.riverways_assign_account_type(uuid,text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.riverways_assign_account_type(uuid,text) TO authenticated, service_role;
