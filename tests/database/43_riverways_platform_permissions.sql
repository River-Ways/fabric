-- River Ways explicit platform-role authorization and audit regression.
-- Runs only against the disposable PostgreSQL CI database after all migrations.
\set ON_ERROR_STOP on

create or replace function auth.role()
returns text language sql stable as $$
  select coalesce(nullif(current_setting('request.jwt.claim.role', true), ''), 'authenticated');
$$;

\set owner_one 'aaaa0000-0000-4000-8000-00000000dd01'
\set owner_two 'aaaa0000-0000-4000-8000-00000000dd02'
\set finance_user 'aaaa0000-0000-4000-8000-00000000dd03'
\set allowlisted_ungranted 'aaaa0000-0000-4000-8000-00000000dd04'
\set outsider 'aaaa0000-0000-4000-8000-00000000dd05'
\set security_user 'aaaa0000-0000-4000-8000-00000000dd06'
\set support_user 'aaaa0000-0000-4000-8000-00000000dd07'
\set auditor_user 'aaaa0000-0000-4000-8000-00000000dd08'
\set finance_matrix_user 'aaaa0000-0000-4000-8000-00000000dd09'
select set_config('riverways.test.owner_one', :'owner_one', false);
select set_config('riverways.test.owner_two', :'owner_two', false);
select set_config('riverways.test.finance_user', :'finance_user', false);
select set_config('riverways.test.allowlisted_ungranted', :'allowlisted_ungranted', false);
select set_config('riverways.test.outsider', :'outsider', false);
select set_config('riverways.test.security_user', :'security_user', false);
select set_config('riverways.test.support_user', :'support_user', false);
select set_config('riverways.test.auditor_user', :'auditor_user', false);
select set_config('riverways.test.finance_matrix_user', :'finance_matrix_user', false);

insert into auth.users(id,email) values
  (:'owner_one','platform-owner-one@riverways.test'),
  (:'owner_two','platform-owner-two@riverways.test'),
  (:'finance_user','platform-finance@riverways.test'),
  (:'allowlisted_ungranted','platform-allowlisted@riverways.test'),
  (:'outsider','platform-outsider@riverways.test'),
  (:'security_user','platform-security@riverways.test'),
  (:'support_user','platform-support@riverways.test'),
  (:'auditor_user','platform-auditor@riverways.test'),
  (:'finance_matrix_user','platform-finance-matrix@riverways.test')
on conflict (id) do update set email = excluded.email;

insert into public.riverways_admins(email) values
  ('platform-owner-one@riverways.test'),
  ('platform-owner-two@riverways.test'),
  ('platform-finance@riverways.test'),
  ('platform-allowlisted@riverways.test'),
  ('platform-security@riverways.test'),
  ('platform-support@riverways.test'),
  ('platform-auditor@riverways.test'),
  ('platform-finance-matrix@riverways.test')
on conflict (email) do nothing;

-- Verify the actual PostgreSQL function ACLs, not only the in-function role checks.
do $$
begin
  if has_table_privilege('anon',
       'public.riverways_platform_role_grants', 'SELECT')
     or has_table_privilege('authenticated',
       'public.riverways_platform_role_grants', 'SELECT')
     or not has_table_privilege('service_role',
       'public.riverways_platform_role_grants', 'SELECT') then
    raise exception 'platform grant table ACL is not service-role-only';
  end if;
  if has_table_privilege('anon',
       'public.riverways_platform_role_audit', 'SELECT')
     or has_table_privilege('authenticated',
       'public.riverways_platform_role_audit', 'SELECT')
     or not has_table_privilege('service_role',
       'public.riverways_platform_role_audit', 'SELECT') then
    raise exception 'platform audit table ACL is not service-role-only';
  end if;
  if has_function_privilege('anon',
       'public.has_riverways_permission(text)', 'EXECUTE')
     or not has_function_privilege('authenticated',
       'public.has_riverways_permission(text)', 'EXECUTE') then
    raise exception 'permission-check RPC ACL is not authenticated-only';
  end if;
  if has_function_privilege('anon',
       'public.riverways_grant_platform_role(uuid,text,text,uuid)', 'EXECUTE')
     or has_function_privilege('authenticated',
       'public.riverways_grant_platform_role(uuid,text,text,uuid)', 'EXECUTE')
     or not has_function_privilege('service_role',
       'public.riverways_grant_platform_role(uuid,text,text,uuid)', 'EXECUTE') then
    raise exception 'grant RPC ACL is not service-role-only';
  end if;
  if has_function_privilege('anon',
       'public.riverways_revoke_platform_role(uuid,text,text,uuid)', 'EXECUTE')
     or has_function_privilege('authenticated',
       'public.riverways_revoke_platform_role(uuid,text,text,uuid)', 'EXECUTE')
     or not has_function_privilege('service_role',
       'public.riverways_revoke_platform_role(uuid,text,text,uuid)', 'EXECUTE') then
    raise exception 'revoke RPC ACL is not service-role-only';
  end if;
end $$;

-- A legacy allowlist entry alone must not confer platform permissions.
select set_config('request.jwt.claims', json_build_object('sub', :'allowlisted_ungranted')::text, false);
select set_config('request.jwt.claim.role', 'authenticated', false);
do $$
begin
  if public.has_riverways_permission('platform.governance') then
    raise exception 'allowlist-only operator unexpectedly has platform governance';
  end if;
  if public.has_riverways_permission('not.a.real.permission') then
    raise exception 'unknown permission unexpectedly granted';
  end if;
end $$;

-- Seed the first owner as the reviewed control-plane bootstrap would.
-- This direct fixture insert is intentionally outside the client RPC path.
with first_grant as (
  insert into public.riverways_platform_role_grants(user_id, role_key, granted_by, reason)
  values (:'owner_one', 'platform_owner', null, 'CI bootstrap owner fixture')
  returning id, user_id, role_key, reason
)
insert into public.riverways_platform_role_audit
  (grant_id, target_user_id, role_key, action, actor_user_id, actor_role, reason)
select id, user_id, role_key, 'granted', null, 'bootstrap_operator', reason
from first_grant;

-- Seed one fixture for each remaining role so the complete permission matrix
-- is exercised independently of the grant/revoke audit-count assertions.
insert into public.riverways_platform_role_grants(user_id, role_key, granted_by, reason)
values
  (:'owner_two', 'platform_admin', :'owner_one', 'CI platform admin matrix'),
  (:'finance_matrix_user', 'finance_admin', :'owner_one', 'CI finance matrix'),
  (:'security_user', 'security_admin', :'owner_one', 'CI security matrix'),
  (:'support_user', 'support_operator', :'owner_one', 'CI support matrix'),
  (:'auditor_user', 'auditor', :'owner_one', 'CI auditor matrix');

-- Verify every role against every permission in the final 18-key map.
do $$
declare
  v_role record;
  v_permission record;
  v_expected boolean;
begin
  for v_role in
    select * from (values
      ('platform_owner', current_setting('riverways.test.owner_one')::uuid,
       array['platform.governance','platform.accounts.read','platform.errors.read',
         'platform.ai_activity.read','platform.operations.read','platform.accounts.manage',
         'security.reports.read','security.reports.manage','security.audit.read',
         'support.cases.read','finance.operations','platform.audit.read',
         'platform.activity.read','platform.org_activity.read','platform.integrity.read',
         'platform.user_activity.read','platform.global_search.read','finance.payment.confirm']),
      ('platform_admin', current_setting('riverways.test.owner_two')::uuid,
       array['platform.accounts.read','platform.errors.read','platform.ai_activity.read',
         'platform.operations.read','platform.accounts.manage','support.cases.read',
         'platform.activity.read','platform.org_activity.read','platform.integrity.read']),
      ('security_admin', current_setting('riverways.test.security_user')::uuid,
       array['security.reports.read','security.reports.manage','security.audit.read']),
      ('support_operator', current_setting('riverways.test.support_user')::uuid,
       array['support.cases.read']),
      ('finance_admin', current_setting('riverways.test.finance_matrix_user')::uuid,
       array['finance.operations','finance.payment.confirm']),
      ('auditor', current_setting('riverways.test.auditor_user')::uuid,
       array['platform.operations.read','security.audit.read','platform.audit.read'])
    ) as roles(role_key, user_id, allowed_permissions)
  loop
    perform set_config('request.jwt.claims',
      json_build_object('sub', v_role.user_id)::text, false);
    perform set_config('request.jwt.claim.role', 'authenticated', false);
    for v_permission in
      select permission_key from (values
        ('platform.governance'),('platform.accounts.read'),('platform.errors.read'),
        ('platform.ai_activity.read'),('platform.operations.read'),('platform.accounts.manage'),
        ('security.reports.read'),('security.reports.manage'),('security.audit.read'),
        ('support.cases.read'),('finance.operations'),('platform.audit.read'),
        ('platform.activity.read'),('platform.org_activity.read'),('platform.integrity.read'),
        ('platform.user_activity.read'),('platform.global_search.read'),('finance.payment.confirm'),
        ('not.a.real.permission')
      ) as permissions(permission_key)
    loop
      v_expected := v_permission.permission_key = any(v_role.allowed_permissions);
      if public.has_riverways_permission(v_permission.permission_key) is distinct from v_expected then
        raise exception 'permission matrix mismatch: role %, permission %, expected %',
          v_role.role_key, v_permission.permission_key, v_expected;
      end if;
    end loop;
  end loop;
end $$;

select set_config('request.jwt.claims', json_build_object('sub', :'owner_one')::text, false);
select set_config('request.jwt.claim.role', 'service_role', false);

-- Client-role invocation of the service-role-only grant RPC must fail.
select set_config('request.jwt.claim.role', 'authenticated', false);
do $$
begin
  begin
    perform public.riverways_grant_platform_role(
      (current_setting('request.jwt.claims')::jsonb->>'sub')::uuid,
      'auditor', 'unauthorized client attempt', (current_setting('request.jwt.claims')::jsonb->>'sub')::uuid
    );
    raise exception 'authenticated caller unexpectedly invoked grant RPC';
  exception when insufficient_privilege then
    null;
  end;
end $$;

-- A service-role caller cannot nominate an allowlisted but unprivileged actor.
select set_config('request.jwt.claim.role', 'service_role', false);
do $$
begin
  begin
    perform public.riverways_grant_platform_role(
      current_setting('riverways.test.finance_user')::uuid, 'finance_admin', 'forged actor attempt', current_setting('riverways.test.allowlisted_ungranted')::uuid
    );
    raise exception 'unprivileged nominated actor unexpectedly granted a role';
  exception when insufficient_privilege then
    null;
  end;
end $$;

-- Even a valid owner cannot grant a platform role to a non-allowlisted target.
do $$
begin
  begin
    perform public.riverways_grant_platform_role(
      current_setting('riverways.test.outsider')::uuid,
      'auditor', 'non-allowlisted target attempt',
      current_setting('riverways.test.owner_one')::uuid
    );
    raise exception 'non-allowlisted target unexpectedly received a platform role';
  exception when insufficient_privilege then
    null;
  end;
end $$;

-- Owner grants finance role; the permission matrix is role-specific.
select public.riverways_grant_platform_role(:'finance_user', 'finance_admin',
  'Finance operations access', :'owner_one');
select set_config('request.jwt.claims', json_build_object('sub', :'finance_user')::text, false);
select set_config('request.jwt.claim.role', 'authenticated', false);
do $$
begin
  if not public.has_riverways_permission('finance.operations') then
    raise exception 'finance_admin missing finance.operations';
  end if;
  if public.has_riverways_permission('platform.governance') then
    raise exception 'finance_admin unexpectedly has platform.governance';
  end if;
end $$;

-- Revoke the finance grant and verify permission loss plus audit pairing.
select set_config('request.jwt.claims', json_build_object('sub', :'owner_one')::text, false);
select set_config('request.jwt.claim.role', 'service_role', false);
select public.riverways_revoke_platform_role(:'finance_user', 'finance_admin',
  'Finance access no longer required', :'owner_one');
select set_config('request.jwt.claims', json_build_object('sub', :'finance_user')::text, false);
select set_config('request.jwt.claim.role', 'authenticated', false);
do $$
begin
  if public.has_riverways_permission('finance.operations') then
    raise exception 'revoked finance grant still confers permission';
  end if;
end $$;

-- Last-owner protection must reject revocation while only one owner is active.
select set_config('request.jwt.claims', json_build_object('sub', :'owner_one')::text, false);
select set_config('request.jwt.claim.role', 'service_role', false);
do $$
begin
  begin
    perform public.riverways_revoke_platform_role(current_setting('riverways.test.owner_one')::uuid, 'platform_owner',
      'Attempt to remove final owner', current_setting('riverways.test.owner_one')::uuid);
    raise exception 'last active platform owner was revoked';
  exception when check_violation then
    null;
  end;
end $$;

-- A second owner allows the first owner to be revoked without orphaning governance.
select public.riverways_grant_platform_role(:'owner_two', 'platform_owner',
  'Second owner continuity', :'owner_one');
select public.riverways_revoke_platform_role(:'owner_one', 'platform_owner',
  'Rotate initial owner access', :'owner_two');

select set_config('request.jwt.claims', json_build_object('sub', :'owner_one')::text, false);
select set_config('request.jwt.claim.role', 'authenticated', false);
do $$
begin
  if public.has_riverways_permission('platform.governance') then
    raise exception 'revoked owner still has governance permission';
  end if;
end $$;

-- Every successful grant/revoke must have a matching, correctly attributed audit row.
do $$
declare
  v_count integer;
begin
  select count(*) into v_count
  from public.riverways_platform_role_audit a
  join public.riverways_platform_role_grants g on g.id = a.grant_id
  where a.target_user_id = g.user_id
    and a.role_key = g.role_key
    and a.actor_user_id is not null
    and a.actor_role = 'platform_owner'
    and a.action in ('granted','revoked');
  if v_count <> 4 then
    raise exception 'expected 4 matching grant/revoke audit rows, found %', v_count;
  end if;
end $$;

select 'RIVERWAYS PLATFORM PERMISSIONS DATABASE SUITE PASS' as result;
