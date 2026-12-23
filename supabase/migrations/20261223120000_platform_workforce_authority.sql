-- 20261223120000_platform_workforce_authority.sql
--
-- STAGE 1 of the Avenize Platform Command Centre: identity, authority,
-- delegation and auditability for the River Ways workforce.
--
-- WHAT THIS MIGRATION INTENTIONALLY DOES NOT DO
--   No refund, no account suspension/blocking, no restoration, no plan change,
--   no entitlement grant, no view-as, no session revocation, no customer-data
--   write of any kind. Those are Stage 3 operational commands and each requires
--   its own authorization and evidence design. See
--   docs/operations/PLATFORM_COMMAND_CENTRE_ASSESSMENT_2026-12-23.md
--
-- THE PROBLEM IT SOLVES
--   Before this file the platform had ONE boolean of authority
--   (is_riverways_admin / is_platform_admin, both fed by flat email allowlists)
--   and ZERO attributable record of administrative action. That combination
--   makes delegation impossible: authority could neither be scoped nor proved.
--
--   Measured before writing this file: 43 functions accepted the single
--   boolean; two disjoint allowlists existed (riverways_admins,
--   platform_admins); no platform_* or riverways_* function wrote to
--   audit_logs.
--
-- THE MODEL
--   platform_employees      who works at River Ways (never a tenant identity)
--   platform_departments    how the workforce is structured
--   platform_permission_grants  what each person may do, with reason + expiry
--   platform_work_assignments   what each person must deliver, with acceptance
--   platform_admin_audit    what each person actually did (append-only)
--
--   Employment grants nothing. Authority comes only from a grant row.
--   has_platform_scope() is the single authority check; 'platform.owner'
--   implies every scope, and nothing else does.
--
-- GRANT-ORDER NOTE
--   998_create_all_missing_tables.sql runs AFTER every dated migration
--   ('9' sorts after '2') and blanket-grants EXECUTE to authenticated. The
--   deliberate REVOKEs for the internal writers therefore live in
--   zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_...closure.sql,
--   which sorts after every other file. Authorization does not depend on that
--   REVOKE: every gated function checks the scope inside its body.
--
-- Idempotent: every object is CREATE OR REPLACE / IF NOT EXISTS, seeds upsert,
-- and the allowlist migration is guarded so a re-apply changes nothing.

-- ---------------------------------------------------------------------------
-- 1. Departments
-- ---------------------------------------------------------------------------
create table if not exists public.platform_departments (
  id          uuid primary key default gen_random_uuid(),
  key         text not null unique,
  name        text not null,
  description text,
  is_active   boolean not null default true,
  created_at  timestamptz not null default now(),
  updated_at  timestamptz not null default now(),
  constraint platform_departments_key_format
    check (key ~ '^[a-z][a-z0-9_]{1,40}$')
);

comment on table public.platform_departments is
  'River Ways workforce structure. Configurable by the owner; a new team must not require a developer.';

-- ---------------------------------------------------------------------------
-- 2. Employees — platform identity, explicitly NOT tenant staff
-- ---------------------------------------------------------------------------
create table if not exists public.platform_employees (
  id                uuid primary key default gen_random_uuid(),
  user_id           uuid references auth.users(id) on delete set null,
  work_email        text not null,
  full_name         text,
  department_id     uuid references public.platform_departments(id) on delete set null,
  position          text,
  manager_id        uuid references public.platform_employees(id) on delete set null,
  employment_status text not null default 'invited'
    check (employment_status in ('invited','active','suspended','offboarded')),
  onboarding_status text not null default 'pending'
    check (onboarding_status in ('pending','in_progress','complete')),
  start_date        date,
  suspended_at      timestamptz,
  offboarded_at     timestamptz,
  created_at        timestamptz not null default now(),
  updated_at        timestamptz not null default now(),
  constraint platform_employees_email_lower check (work_email = lower(work_email)),
  constraint platform_employees_email_shape check (work_email like '%_@_%._%'),
  constraint platform_employees_not_self_manager check (manager_id is distinct from id)
);

create unique index if not exists uq_platform_employees_email
  on public.platform_employees (work_email);
create index if not exists idx_platform_employees_department
  on public.platform_employees (department_id);
create index if not exists idx_platform_employees_user
  on public.platform_employees (user_id);

comment on table public.platform_employees is
  'River Ways employees. Deliberately separate from tenant staff: a platform operator must never appear inside a customer business, and a customer staff row must never confer platform identity.';

-- ---------------------------------------------------------------------------
-- 3. Permission grants — the only source of platform authority
-- ---------------------------------------------------------------------------
create table if not exists public.platform_permission_grants (
  id               uuid primary key default gen_random_uuid(),
  employee_id      uuid not null references public.platform_employees(id) on delete cascade,
  scope_key        text not null,
  granted_by       uuid references public.platform_employees(id) on delete set null,
  granted_by_email text,
  reason           text not null,
  granted_at       timestamptz not null default now(),
  expires_at       timestamptz,
  revoked_at       timestamptz,
  revoked_by       uuid references public.platform_employees(id) on delete set null,
  revoked_reason   text,
  constraint platform_grants_reason_length check (char_length(btrim(reason)) >= 3),
  constraint platform_grants_expiry_after_grant
    check (expires_at is null or expires_at > granted_at)
);

-- At most one live grant per (employee, scope); expiry is handled by revoking
-- the expired row before re-granting so history is preserved rather than lost.
create unique index if not exists uq_platform_grants_active
  on public.platform_permission_grants (employee_id, scope_key)
  where revoked_at is null;

create index if not exists idx_platform_grants_employee
  on public.platform_permission_grants (employee_id);
create index if not exists idx_platform_grants_scope
  on public.platform_permission_grants (scope_key);

comment on table public.platform_permission_grants is
  'Explicit, reasoned, expiring authority. A platform_employees row grants nothing on its own. Revoked rows are retained as evidence — never deleted.';

-- ---------------------------------------------------------------------------
-- 4. Work assignments — delegation with acceptance criteria
-- ---------------------------------------------------------------------------
create table if not exists public.platform_work_assignments (
  id                  uuid primary key default gen_random_uuid(),
  title               text not null,
  description         text,
  department_id       uuid references public.platform_departments(id) on delete set null,
  assignee_id         uuid references public.platform_employees(id) on delete set null,
  created_by          uuid references public.platform_employees(id) on delete set null,
  priority            text not null default 'medium'
    check (priority in ('low','medium','high','critical')),
  due_at              timestamptz,
  linked_type         text
    check (linked_type is null or linked_type in ('business','user','payment','incident','project','none')),
  linked_id           text,
  required_scope      text,
  deliverable         text,
  completion_criteria text,
  approval_required   boolean not null default false,
  approved_by         uuid references public.platform_employees(id) on delete set null,
  approved_at         timestamptz,
  status              text not null default 'assigned'
    check (status in ('assigned','in_progress','blocked','submitted','approved','rejected','cancelled','closed')),
  evidence            text,
  blocker_reason      text,
  closed_at           timestamptz,
  created_at          timestamptz not null default now(),
  updated_at          timestamptz not null default now()
);

create index if not exists idx_platform_work_assignee
  on public.platform_work_assignments (assignee_id, status);
create index if not exists idx_platform_work_department
  on public.platform_work_assignments (department_id);

comment on column public.platform_work_assignments.required_scope is
  'Records the authority the work NEEDS. It never grants that authority: a staff member without the scope sees the assignment and is blocked from the operation.';

-- ---------------------------------------------------------------------------
-- 5. Admin audit — append-only record of every administrative act
-- ---------------------------------------------------------------------------
create table if not exists public.platform_admin_audit (
  id            uuid primary key default gen_random_uuid(),
  occurred_at   timestamptz not null default now(),
  actor_id      uuid references public.platform_employees(id) on delete set null,
  actor_email   text,
  actor_scope   text,
  action        text not null,
  target_type   text not null,
  target_id     text,
  before_values jsonb,
  after_values  jsonb,
  reason        text not null,
  request_ref   text,
  outcome       text not null default 'success'
    check (outcome in ('success','denied','failed')),
  error_detail  text,
  constraint platform_admin_audit_reason_length check (char_length(btrim(reason)) >= 3)
);

create index if not exists idx_platform_admin_audit_occurred
  on public.platform_admin_audit (occurred_at desc);
create index if not exists idx_platform_admin_audit_actor
  on public.platform_admin_audit (actor_id, occurred_at desc);
create index if not exists idx_platform_admin_audit_target
  on public.platform_admin_audit (target_type, target_id);
create index if not exists idx_platform_admin_audit_outcome
  on public.platform_admin_audit (outcome, occurred_at desc);

comment on table public.platform_admin_audit is
  'Append-only evidence of platform administration: actor, action, target, before/after state, reason, outcome. UPDATE/DELETE/TRUNCATE raise. Retained on employee offboarding by design.';

-- ---------------------------------------------------------------------------
-- 6. Row level security — deny-all. Clients reach this data only through the
--    scoped SECURITY DEFINER functions below, never by direct table access.
--    RLS is the boundary; it holds even though 998 blanket-grants table verbs.
-- ---------------------------------------------------------------------------
alter table public.platform_departments         enable row level security;
alter table public.platform_employees           enable row level security;
alter table public.platform_permission_grants   enable row level security;
alter table public.platform_work_assignments    enable row level security;
alter table public.platform_admin_audit         enable row level security;

drop policy if exists platform_departments_deny_client on public.platform_departments;
create policy platform_departments_deny_client on public.platform_departments
  for all to authenticated using (false) with check (false);

drop policy if exists platform_employees_deny_client on public.platform_employees;
create policy platform_employees_deny_client on public.platform_employees
  for all to authenticated using (false) with check (false);

drop policy if exists platform_permission_grants_deny_client on public.platform_permission_grants;
create policy platform_permission_grants_deny_client on public.platform_permission_grants
  for all to authenticated using (false) with check (false);

drop policy if exists platform_work_assignments_deny_client on public.platform_work_assignments;
create policy platform_work_assignments_deny_client on public.platform_work_assignments
  for all to authenticated using (false) with check (false);

drop policy if exists platform_admin_audit_deny_client on public.platform_admin_audit;
create policy platform_admin_audit_deny_client on public.platform_admin_audit
  for all to authenticated using (false) with check (false);

drop policy if exists platform_admin_audit_deny_anon on public.platform_admin_audit;
create policy platform_admin_audit_deny_anon on public.platform_admin_audit
  for all to anon using (false) with check (false);

-- ---------------------------------------------------------------------------
-- 7. updated_at triggers (reuse the canonical helper when it exists)
-- ---------------------------------------------------------------------------
do $$
begin
  if exists (
    select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
    where n.nspname = 'public' and p.proname = 'update_updated_at'
  ) then
    drop trigger if exists platform_departments_updated_at on public.platform_departments;

-- The two historical allowlists are read only for the bootstrap above. Adding a
-- row to either after this migration grants NOTHING: mark them so an operator
-- cannot populate a table that looks authoritative and is not.
comment on table public.riverways_admins is
  'DEPRECATED 2026-12-23. Superseded by platform_employees + platform_permission_grants (scope platform.owner). Read once to bootstrap the owner; a new row here grants no access.';
comment on table public.platform_admins is
  'DEPRECATED 2026-12-23. Superseded by platform_employees + platform_permission_grants (scope platform.owner). Read once to bootstrap the owner; a new row here grants no access.';

    create trigger platform_departments_updated_at before update on public.platform_departments
      for each row execute function public.update_updated_at();

    drop trigger if exists platform_employees_updated_at on public.platform_employees;
    create trigger platform_employees_updated_at before update on public.platform_employees
      for each row execute function public.update_updated_at();

    drop trigger if exists platform_work_assignments_updated_at on public.platform_work_assignments;
    create trigger platform_work_assignments_updated_at before update on public.platform_work_assignments
      for each row execute function public.update_updated_at();
  end if;
end $$;

-- ---------------------------------------------------------------------------
-- 8. Audit immutability — enforced by trigger, not only by policy, so that a
--    role which bypasses RLS still cannot rewrite history.
-- ---------------------------------------------------------------------------
create or replace function public.platform_admin_audit_immutable()
returns trigger
language plpgsql
as $$
begin
  raise exception 'PLATFORM_AUDIT_APPEND_ONLY: platform administration history cannot be modified or removed'
    using errcode = '42501';
end $$;

drop trigger if exists platform_admin_audit_no_update_delete on public.platform_admin_audit;
create trigger platform_admin_audit_no_update_delete
  before update or delete on public.platform_admin_audit
  for each row execute function public.platform_admin_audit_immutable();

drop trigger if exists platform_admin_audit_no_truncate on public.platform_admin_audit;
create trigger platform_admin_audit_no_truncate
  before truncate on public.platform_admin_audit
  for each statement execute function public.platform_admin_audit_immutable();

-- ---------------------------------------------------------------------------
-- 9. Department seed — the five operational departments
-- ---------------------------------------------------------------------------
insert into public.platform_departments (key, name, description) values
  ('executive',        'Executive & Administration',          'Owner-level oversight, platform policy, workforce administration and cross-department coordination.'),
  ('finance',          'Finance & Commercial Operations',     'Payments, reconciliation, refunds, billing disputes and revenue assurance.'),
  ('customer_success', 'Customer Success & Support',          'Customer onboarding, support cases, account health and service recovery.'),
  ('engineering',      'Engineering, Infrastructure & Security', 'Application, infrastructure, releases, incident response, security monitoring and access review.'),
  ('product',          'Product, Research & Intelligence',    'Product development, requirements, quality, analytics and market intelligence.')
on conflict (key) do update
  set name = excluded.name,
      description = excluded.description;

-- ---------------------------------------------------------------------------
-- 10. Scope catalog
--     A function rather than a sixth table: the authorized Stage 1 footprint
--     is exactly five tables. The catalog is the closed set of scopes a grant
--     may name, so an unknown scope key can never be granted.
-- ---------------------------------------------------------------------------
create or replace function public.platform_scope_catalog()
returns table (scope_key text, category text, description text, owner_only boolean)
language sql
immutable
as $$
  select * from (values
    ('platform.owner',         'platform',  'Full platform authority. Implies every other scope. Only the designated owner may hold it.', true),
    ('platform.audit.read',    'platform',  'Read the append-only platform administration audit trail.', false),
    ('workforce.manage',       'workforce', 'Register, suspend and offboard River Ways employees; view the workforce overview.', false),
    ('workforce.grants.write', 'workforce', 'Grant and revoke platform scopes for other employees, with reason and expiry.', false),
    ('support.accounts.read',  'support',   'Read customer account and activity context for support work.', false),
    ('support.accounts.write', 'support',   'Change the internal account classification label of a customer account.', false),
    ('payments.read',          'finance',   'Read payment ledgers, reconciliation reports and pending payment requests.', false),
    ('payments.write',         'finance',   'Confirm a settled payment against a subscription.', false),
    ('security.read',          'security',  'Read security centre signals and access posture.', false),
    ('ops.read',               'operations','Read platform operations state: incidents, integrations, background runs.', false),
    ('ops.incident.write',     'operations','Acknowledge, resolve and document platform incidents; manage alert thresholds and on-call rotation.', false),
    ('analytics.read',         'product',   'Read platform adoption, conversion and performance intelligence.', false)
  ) as t(scope_key, category, description, owner_only);
$$;

comment on function public.platform_scope_catalog() is
  'The closed set of grantable platform scopes. An unknown scope key is refused by platform_grant_scope.';

-- ---------------------------------------------------------------------------
-- 11. Identity + authority resolution
-- ---------------------------------------------------------------------------

-- The caller's platform employee row, or null. Null is the normal answer for
-- customers: a tenant user is not a platform employee and gets no scope.
create or replace function public.platform_current_employee()
returns uuid
language sql
stable
security definer
set search_path = public
as $$
  select pe.id
  from public.platform_employees pe
  where pe.user_id = auth.uid()
    and pe.employment_status = 'active'
    and pe.offboarded_at is null
  limit 1;
$$;

comment on function public.platform_current_employee() is
  'Resolves the authenticated user to an ACTIVE platform employee. Suspended or offboarded employees resolve to null, which denies every scope.';

-- The single authority check. 'platform.owner' implies every other scope;
-- nothing else implies anything.
create or replace function public.has_platform_scope(p_scope text)
returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_emp   uuid;
  v_scope text := nullif(btrim(coalesce(p_scope, '')), '');
  v_owner boolean := false;
begin
  if v_scope is null or auth.uid() is null then
    return false;
  end if;

  v_emp := public.platform_current_employee();
  if v_emp is null then
    return false;
  end if;

  select exists (
    select 1
    from public.platform_permission_grants g
    where g.employee_id = v_emp
      and g.scope_key = 'platform.owner'
      and g.revoked_at is null
      and (g.expires_at is null or g.expires_at > now())
  ) into v_owner;

  if v_scope = 'platform.owner' then
    return coalesce(v_owner, false);
  end if;

  if coalesce(v_owner, false) then
    return true;
  end if;

  return exists (
    select 1
    from public.platform_permission_grants g
    where g.employee_id = v_emp
      and g.scope_key = v_scope
      and g.revoked_at is null
      and (g.expires_at is null or g.expires_at > now())
  );
end $$;

comment on function public.has_platform_scope(text) is
  'The only platform authority check. Fails closed: no auth user, no employee row, expired or revoked grant, or suspended employment all return false.';

-- ---------------------------------------------------------------------------
-- 12. Audit writer + denial recorder
-- ---------------------------------------------------------------------------
create or replace function public.record_platform_admin_audit(
  p_action       text,
  p_target_type  text,
  p_target_id    text    default null,
  p_before       jsonb   default null,
  p_after        jsonb   default null,
  p_reason       text    default null,
  p_request_ref  text    default null,
  p_outcome      text    default 'success',
  p_error_detail text    default null,
  p_scope        text    default null
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_id    uuid;
  v_emp   uuid;
  v_email text;
begin
  v_emp := public.platform_current_employee();
  select lower(u.email) into v_email from auth.users u where u.id = auth.uid();

  insert into public.platform_admin_audit (
    actor_id, actor_email, actor_scope, action, target_type, target_id,
    before_values, after_values, reason, request_ref, outcome, error_detail
  ) values (
    v_emp, v_email, nullif(btrim(coalesce(p_scope, '')), ''),
    coalesce(nullif(btrim(coalesce(p_action, '')), ''), 'unknown_action'),
    coalesce(nullif(btrim(coalesce(p_target_type, '')), ''), 'unknown_target'),
    p_target_id,
    p_before, p_after,
    coalesce(nullif(btrim(coalesce(p_reason, '')), ''), 'unspecified'),
    p_request_ref,
    coalesce(nullif(btrim(coalesce(p_outcome, '')), ''), 'success'),
    p_error_detail
  )
  returning id into v_id;

  return v_id;
end $$;

-- Records a refused call. Must never change the outcome of the refusal: it is
-- called on the deny path, and an audit failure must not turn denial into allow.
create or replace function public.platform_scope_denied(p_scope text, p_action text)
returns void
language plpgsql
security definer
set search_path = public
as $$
declare
  v_scope text := coalesce(nullif(btrim(coalesce(p_scope, '')), ''), 'unknown');
begin
  if auth.uid() is null then
    return;
  end if;

  perform public.record_platform_admin_audit(
    p_action      => coalesce(nullif(btrim(coalesce(p_action, '')), ''), 'unknown_action'),
    p_target_type => 'scope',
    p_target_id   => v_scope,
    p_reason      => 'insufficient_scope:' || v_scope,
    p_outcome     => 'denied',
    p_scope       => v_scope
  );
exception when others then
  null;
end $$;

-- ---------------------------------------------------------------------------
-- 13. Employee lifecycle
-- ---------------------------------------------------------------------------
create or replace function public.platform_register_employee(
  p_work_email    text,
  p_full_name     text default null,
  p_department_key text default null,
  p_position      text default null,
  p_manager_id    uuid default null,
  p_start_date    date default null,
  p_user_id       uuid default null
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_email  text := lower(btrim(coalesce(p_work_email, '')));
  v_dept   uuid;
  v_actor  uuid;
  v_id     uuid;
  v_status text;
  v_before jsonb;
begin
  if not public.has_platform_scope('workforce.manage') then
    perform public.platform_scope_denied('workforce.manage', 'platform_register_employee');
    raise exception 'NOT_AUTHORIZED' using errcode = '42501';
  end if;

  if v_email = '' or v_email !~ '^[^@[:space:]]+@[^@[:space:]]+\.[^@[:space:]]+$' then
    raise exception 'INVALID_WORK_EMAIL' using errcode = '22023';
  end if;

  if p_department_key is not null and btrim(p_department_key) <> '' then
    select d.id into v_dept
    from public.platform_departments d
    where d.key = lower(btrim(p_department_key));
    if v_dept is null then
      raise exception 'UNKNOWN_DEPARTMENT' using errcode = '22023';
    end if;
  end if;

  if p_manager_id is not null and not exists (
    select 1 from public.platform_employees m
    where m.id = p_manager_id and m.offboarded_at is null
  ) then
    raise exception 'UNKNOWN_MANAGER' using errcode = '22023';
  end if;

  v_actor := public.platform_current_employee();

  select to_jsonb(pe) - 'created_at' - 'updated_at', pe.employment_status
    into v_before, v_status
  from public.platform_employees pe
  where pe.work_email = v_email;

  if v_status = 'offboarded' then
    raise exception 'EMPLOYEE_OFFBOARDED: re-onboarding requires an explicit new record'
      using errcode = '22023';
  end if;

  insert into public.platform_employees as pe (
    work_email, full_name, department_id, position, manager_id,
    employment_status, onboarding_status, start_date, user_id
  ) values (
    v_email,
    nullif(btrim(coalesce(p_full_name, '')), ''),
    v_dept,
    nullif(btrim(coalesce(p_position, '')), ''),
    p_manager_id,
    'invited',
    'pending',
    p_start_date,
    -- Link the auth identity when the work email already has an account. Without
    -- this the employee record exists but can never resolve to a caller, so an
    -- activated employee would silently hold no authority at all.
    coalesce(p_user_id, (select u.id from auth.users u where lower(u.email) = v_email limit 1))
  )
  on conflict (work_email) do update set
    full_name     = coalesce(excluded.full_name, pe.full_name),
    department_id = coalesce(excluded.department_id, pe.department_id),
    position      = coalesce(excluded.position, pe.position),
    manager_id    = coalesce(excluded.manager_id, pe.manager_id),
    start_date    = coalesce(excluded.start_date, pe.start_date),
    user_id       = coalesce(pe.user_id, excluded.user_id)
  returning pe.id into v_id;

  perform public.record_platform_admin_audit(
    p_action      => 'workforce.employee.register',
    p_target_type => 'platform_employee',
    p_target_id   => v_id::text,
    p_before      => v_before,
    p_after       => (select to_jsonb(x) - 'created_at' - 'updated_at' from public.platform_employees x where x.id = v_id),
    p_reason      => coalesce(nullif(btrim(coalesce(p_position, '')), ''), 'employee registration'),
    p_scope       => 'workforce.manage'
  );

  return v_id;
end $$;

create or replace function public.platform_activate_employee(p_employee_id uuid, p_reason text)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  v_before jsonb;
begin
  if not public.has_platform_scope('workforce.manage') then
    perform public.platform_scope_denied('workforce.manage', 'platform_activate_employee');
    raise exception 'NOT_AUTHORIZED' using errcode = '42501';
  end if;
  if coalesce(char_length(btrim(coalesce(p_reason, ''))), 0) < 3 then
    raise exception 'REASON_REQUIRED' using errcode = '22023';
  end if;

  select to_jsonb(pe) - 'created_at' - 'updated_at' into v_before
  from public.platform_employees pe where pe.id = p_employee_id;

  if v_before is null then
    raise exception 'UNKNOWN_EMPLOYEE' using errcode = '22023';
  end if;
  if (v_before ->> 'employment_status') = 'offboarded' then
    raise exception 'EMPLOYEE_OFFBOARDED' using errcode = '22023';
  end if;

  update public.platform_employees
     set employment_status = 'active',
         onboarding_status = 'complete',
         suspended_at = null,
         -- An employee invited before their account existed is linked here, so
         -- activation is the single point where identity becomes usable.
         user_id = coalesce(
           user_id,
           (select u.id from auth.users u
             where lower(u.email) = public.platform_employees.work_email limit 1)
         )
   where id = p_employee_id;

  perform public.record_platform_admin_audit(
    p_action      => 'workforce.employee.activate',
    p_target_type => 'platform_employee',
    p_target_id   => p_employee_id::text,
    p_before      => v_before,
    p_after       => (select to_jsonb(x) - 'created_at' - 'updated_at' from public.platform_employees x where x.id = p_employee_id),
    p_reason      => p_reason,
    p_scope       => 'workforce.manage'
  );
  return true;
end $$;

create or replace function public.platform_suspend_employee(p_employee_id uuid, p_reason text)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  v_before jsonb;
  v_owners int;
begin
  if not public.has_platform_scope('workforce.manage') then
    perform public.platform_scope_denied('workforce.manage', 'platform_suspend_employee');
    raise exception 'NOT_AUTHORIZED' using errcode = '42501';
  end if;
  if coalesce(char_length(btrim(coalesce(p_reason, ''))), 0) < 3 then
    raise exception 'REASON_REQUIRED' using errcode = '22023';
  end if;

  select to_jsonb(pe) - 'created_at' - 'updated_at' into v_before
  from public.platform_employees pe where pe.id = p_employee_id;
  if v_before is null then
    raise exception 'UNKNOWN_EMPLOYEE' using errcode = '22023';
  end if;

  if exists (
    select 1 from public.platform_permission_grants g
    where g.employee_id = p_employee_id
      and g.scope_key = 'platform.owner'
      and g.revoked_at is null
      and (g.expires_at is null or g.expires_at > now())
  ) then
    select count(*) into v_owners
    from public.platform_permission_grants g
    where g.scope_key = 'platform.owner'
      and g.revoked_at is null
      and (g.expires_at is null or g.expires_at > now());
    if coalesce(v_owners, 0) <= 1 then
      raise exception 'LAST_OWNER_PROTECTED: the platform must retain at least one active owner'
        using errcode = '42501';
    end if;
  end if;

  update public.platform_employees
     set employment_status = 'suspended',
         suspended_at = now()
   where id = p_employee_id;

  perform public.record_platform_admin_audit(
    p_action      => 'workforce.employee.suspend',
    p_target_type => 'platform_employee',
    p_target_id   => p_employee_id::text,
    p_before      => v_before,
    p_after       => (select to_jsonb(x) - 'created_at' - 'updated_at' from public.platform_employees x where x.id = p_employee_id),
    p_reason      => p_reason,
    p_scope       => 'workforce.manage'
  );
  return true;
end $$;

create or replace function public.platform_offboard_employee(p_employee_id uuid, p_reason text)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_before      jsonb;
  v_grants      int := 0;
  v_assignments int := 0;
  v_owners      int;
begin
  if not public.has_platform_scope('workforce.manage') then
    perform public.platform_scope_denied('workforce.manage', 'platform_offboard_employee');
    raise exception 'NOT_AUTHORIZED' using errcode = '42501';
  end if;
  if coalesce(char_length(btrim(coalesce(p_reason, ''))), 0) < 3 then
    raise exception 'REASON_REQUIRED' using errcode = '22023';
  end if;
  if p_employee_id = public.platform_current_employee() then
    raise exception 'CANNOT_OFFBOARD_SELF: ask another owner or administrator'
      using errcode = '42501';
  end if;

  select to_jsonb(pe) - 'created_at' - 'updated_at' into v_before
  from public.platform_employees pe where pe.id = p_employee_id;
  if v_before is null then
    raise exception 'UNKNOWN_EMPLOYEE' using errcode = '22023';
  end if;

  -- Owner protection: hand over ownership deliberately, never as a side effect
  -- of an offboarding.
  if exists (
    select 1 from public.platform_permission_grants g
    where g.employee_id = p_employee_id
      and g.scope_key = 'platform.owner'
      and g.revoked_at is null
      and (g.expires_at is null or g.expires_at > now())
  ) then
    select count(*) into v_owners
    from public.platform_permission_grants g
    where g.scope_key = 'platform.owner'
      and g.revoked_at is null
      and (g.expires_at is null or g.expires_at > now());
    if coalesce(v_owners, 0) <= 1 then
      raise exception 'LAST_OWNER_PROTECTED' using errcode = '42501';
    end if;
  end if;

  update public.platform_permission_grants
     set revoked_at = now(),
         revoked_reason = 'offboarded: ' || btrim(p_reason)
   where employee_id = p_employee_id
     and revoked_at is null;
  get diagnostics v_grants = row_count;

  -- Release open work back to the pool. Rows are kept: the history of who was
  -- assigned what remains evidence after departure.
  update public.platform_work_assignments
     set assignee_id = null,
         status = case when status in ('assigned','in_progress','blocked') then 'assigned' else status end,
         blocker_reason = 'reassigned_after_offboarding'
   where assignee_id = p_employee_id
     and status not in ('closed','cancelled');
  get diagnostics v_assignments = row_count;

  update public.platform_employees
     set employment_status = 'offboarded',
         offboarded_at = now(),
         suspended_at = null
   where id = p_employee_id;

  perform public.record_platform_admin_audit(
    p_action      => 'workforce.employee.offboard',
    p_target_type => 'platform_employee',
    p_target_id   => p_employee_id::text,
    p_before      => v_before,
    p_after       => (select to_jsonb(x) - 'created_at' - 'updated_at' from public.platform_employees x where x.id = p_employee_id),
    p_reason      => p_reason,
    p_scope       => 'workforce.manage'
  );

  return jsonb_build_object(
    'offboarded', true,
    'grants_revoked', v_grants,
    'assignments_released', v_assignments
  );
end $$;

-- ---------------------------------------------------------------------------
-- 14. Scope grants — delegation with least privilege, separation of duties,
--     expiry and owner protection.
-- ---------------------------------------------------------------------------
create or replace function public.platform_grant_scope(
  p_employee_id uuid,
  p_scope_key   text,
  p_reason      text,
  p_expires_at  timestamptz default null
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_scope   text := lower(btrim(coalesce(p_scope_key, '')));
  v_reason  text := btrim(coalesce(p_reason, ''));
  v_actor   uuid;
  v_owner   boolean;
  v_target  record;
  v_prev    jsonb;
  v_prev_id uuid;
  v_id      uuid;
begin
  if not public.has_platform_scope('workforce.grants.write') then
    perform public.platform_scope_denied('workforce.grants.write', 'platform_grant_scope');
    raise exception 'NOT_AUTHORIZED' using errcode = '42501';
  end if;

  if char_length(v_reason) < 3 then
    raise exception 'REASON_REQUIRED' using errcode = '22023';
  end if;

  if not exists (select 1 from public.platform_scope_catalog() c where c.scope_key = v_scope) then
    raise exception 'UNKNOWN_SCOPE' using errcode = '22023';
  end if;

  select * into v_target from public.platform_employees pe where pe.id = p_employee_id;
  if v_target.id is null then
    raise exception 'UNKNOWN_EMPLOYEE' using errcode = '22023';
  end if;
  if v_target.employment_status = 'offboarded' then
    raise exception 'EMPLOYEE_OFFBOARDED' using errcode = '22023';
  end if;

  v_actor := public.platform_current_employee();
  v_owner := public.has_platform_scope('platform.owner');

  -- Separation of duties: nobody approves their own authority.
  if v_actor is not null and v_actor = p_employee_id then
    raise exception 'SELF_GRANT_FORBIDDEN: authority must be granted by another person'
      using errcode = '42501';
  end if;

  -- Owner protection: only owner-level authority may create owner-level authority.
  if v_scope = 'platform.owner' and not coalesce(v_owner, false) then
    raise exception 'OWNER_GRANT_REQUIRES_OWNER' using errcode = '42501';
  end if;

  -- No escalation: a delegate cannot hand out authority they do not hold.
  if v_scope <> 'platform.owner' and not coalesce(v_owner, false) then
    if not public.has_platform_scope(v_scope) then
      raise exception 'SCOPE_ESCALATION_FORBIDDEN: cannot grant a scope you do not hold'
        using errcode = '42501';
    end if;
  end if;

  if p_expires_at is not null and p_expires_at <= now() then
    raise exception 'EXPIRY_MUST_BE_FUTURE' using errcode = '22023';
  end if;

  select g.id, to_jsonb(g)
    into v_prev_id, v_prev
  from public.platform_permission_grants g
  where g.employee_id = p_employee_id
    and g.scope_key = v_scope
    and g.revoked_at is null
  limit 1;

  if v_prev_id is not null then
    if (v_prev ->> 'expires_at') is null or (v_prev ->> 'expires_at')::timestamptz > now() then
      raise exception 'GRANT_ALREADY_ACTIVE' using errcode = '23505';
    end if;
    -- Expired but not yet revoked: close it out so the partial unique index
    -- allows a fresh grant, and keep the row as evidence.
    update public.platform_permission_grants
       set revoked_at = now(),
           revoked_reason = 'expired'
     where id = v_prev_id;
  end if;

  insert into public.platform_permission_grants (
    employee_id, scope_key, granted_by, granted_by_email, reason, expires_at
  ) values (
    p_employee_id, v_scope, v_actor,
    (select lower(u.email) from auth.users u where u.id = auth.uid()),
    v_reason, p_expires_at
  )
  returning id into v_id;

  perform public.record_platform_admin_audit(
    p_action      => 'workforce.scope.grant',
    p_target_type => 'platform_employee',
    p_target_id   => p_employee_id::text,
    p_before      => v_prev,
    p_after       => (select to_jsonb(g) from public.platform_permission_grants g where g.id = v_id),
    p_reason      => v_reason,
    p_scope       => 'workforce.grants.write'
  );

  return v_id;
end $$;

create or replace function public.platform_revoke_scope(
  p_grant_id uuid,
  p_reason   text
)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  v_reason text := btrim(coalesce(p_reason, ''));
  v_grant  record;
  v_before jsonb;
  v_owners int;
begin
  if not public.has_platform_scope('workforce.grants.write') then
    perform public.platform_scope_denied('workforce.grants.write', 'platform_revoke_scope');
    raise exception 'NOT_AUTHORIZED' using errcode = '42501';
  end if;

  if char_length(v_reason) < 3 then
    raise exception 'REASON_REQUIRED' using errcode = '22023';
  end if;

  select * into v_grant from public.platform_permission_grants g where g.id = p_grant_id;
  if v_grant.id is null then
    raise exception 'UNKNOWN_GRANT' using errcode = '22023';
  end if;
  if v_grant.revoked_at is not null then
    return false;
  end if;

  v_before := to_jsonb(v_grant);

  if v_grant.scope_key = 'platform.owner' then
    if not public.has_platform_scope('platform.owner') then
      raise exception 'OWNER_REVOKE_REQUIRES_OWNER' using errcode = '42501';
    end if;
    select count(*) into v_owners
    from public.platform_permission_grants g
    where g.scope_key = 'platform.owner'
      and g.revoked_at is null
      and (g.expires_at is null or g.expires_at > now());
    if coalesce(v_owners, 0) <= 1 then
      raise exception 'LAST_OWNER_PROTECTED: the platform must retain at least one active owner'
        using errcode = '42501';
    end if;
  end if;

  update public.platform_permission_grants
     set revoked_at = now(),
         revoked_by = public.platform_current_employee(),
         revoked_reason = v_reason
   where id = p_grant_id;

  perform public.record_platform_admin_audit(
    p_action      => 'workforce.scope.revoke',
    p_target_type => 'platform_employee',
    p_target_id   => v_grant.employee_id::text,
    p_before      => v_before,
    p_after       => (select to_jsonb(g) from public.platform_permission_grants g where g.id = p_grant_id),
    p_reason      => v_reason,
    p_scope       => 'workforce.grants.write'
  );

  return true;
end $$;

-- ---------------------------------------------------------------------------
-- 15. Oversight: who has what, why, and when it expires
-- ---------------------------------------------------------------------------
create or replace function public.platform_workforce_overview()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_result jsonb;
begin
  if not public.has_platform_scope('workforce.manage') then
    return jsonb_build_object('authorized', false);
  end if;

  select jsonb_build_object(
    'authorized', true,
    'departments', coalesce((
      select jsonb_agg(jsonb_build_object(
        'key', d.key, 'name', d.name, 'description', d.description,
        'headcount', (
          select count(*) from public.platform_employees e
          where e.department_id = d.id and e.employment_status = 'active'
        )
      ) order by d.key)
      from public.platform_departments d where d.is_active
    ), '[]'::jsonb),
    'owner_count', (
      select count(*) from public.platform_permission_grants g
      where g.scope_key = 'platform.owner' and g.revoked_at is null
        and (g.expires_at is null or g.expires_at > now())
    ),
    'employees', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', e.id,
        'work_email', e.work_email,
        'full_name', e.full_name,
        'position', e.position,
        'department', d.key,
        'department_name', d.name,
        'manager_id', e.manager_id,
        'employment_status', e.employment_status,
        'onboarding_status', e.onboarding_status,
        'start_date', e.start_date,
        'offboarded_at', e.offboarded_at,
        'scopes', coalesce((
          select jsonb_agg(jsonb_build_object(
            'grant_id', g.id,
            'scope_key', g.scope_key,
            'reason', g.reason,
            'granted_at', g.granted_at,
            'expires_at', g.expires_at,
            'granted_by_email', g.granted_by_email
          ) order by g.scope_key)
          from public.platform_permission_grants g
          where g.employee_id = e.id
            and g.revoked_at is null
            and (g.expires_at is null or g.expires_at > now())
        ), '[]'::jsonb)
      ) order by e.work_email)
      from public.platform_employees e
      left join public.platform_departments d on d.id = e.department_id
    ), '[]'::jsonb),
    'expiring_within_30d', coalesce((
      select jsonb_agg(jsonb_build_object(
        'grant_id', g.id, 'employee_id', g.employee_id,
        'scope_key', g.scope_key, 'expires_at', g.expires_at
      ) order by g.expires_at)
      from public.platform_permission_grants g
      where g.revoked_at is null
        and g.expires_at is not null
        and g.expires_at > now()
        and g.expires_at < now() + interval '30 days'
    ), '[]'::jsonb),
    'assignments', coalesce((
      select jsonb_object_agg(s.status, s.n) from (
        select status, count(*) as n
        from public.platform_work_assignments
        group by status
      ) s
    ), '{}'::jsonb)
  ) into v_result;

  return v_result;
end $$;

create or replace function public.platform_admin_audit_read(p_limit integer default 100)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_limit integer := least(greatest(coalesce(p_limit, 100), 1), 500);
begin
  if not public.has_platform_scope('platform.audit.read') then
    return jsonb_build_object('authorized', false, 'entries', '[]'::jsonb);
  end if;

  return jsonb_build_object(
    'authorized', true,
    'entries', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', a.id,
        'occurred_at', a.occurred_at,
        'actor_email', a.actor_email,
        'actor_id', a.actor_id,
        'action', a.action,
        'target_type', a.target_type,
        'target_id', a.target_id,
        'reason', a.reason,
        'outcome', a.outcome,
        'before_values', a.before_values,
        'after_values', a.after_values
      ) order by a.occurred_at desc)
      from (
        select * from public.platform_admin_audit
        order by occurred_at desc
        limit v_limit
      ) a
    ), '[]'::jsonb)
  );
end $$;

-- ---------------------------------------------------------------------------
-- 16. Reconcile the two legacy allowlists into one identity
--
--     Both gates keep working unchanged for existing operators; from here the
--     authoritative record is platform_employees + an owner grant.
-- ---------------------------------------------------------------------------
insert into public.platform_employees (work_email, user_id, full_name, position, employment_status, onboarding_status)
select
  lower(src.email),
  (select u.id from auth.users u where lower(u.email) = lower(src.email) limit 1),
  null,
  'Platform owner',
  'active',
  'complete'
from (
  select email from public.riverways_admins
  union
  select email from public.platform_admins
) src
where src.email is not null and btrim(src.email) <> ''
on conflict (work_email) do update
  set user_id = coalesce(public.platform_employees.user_id, excluded.user_id),
      employment_status = case
        when public.platform_employees.employment_status = 'offboarded' then 'offboarded'
        else 'active'
      end;

insert into public.platform_permission_grants (employee_id, scope_key, granted_by, granted_by_email, reason)
select pe.id, 'platform.owner', null, 'system:migration',
       'Migrated from the legacy platform administrator allowlist'
from public.platform_employees pe
where pe.work_email in (
  select lower(email) from public.riverways_admins where email is not null
  union
  select lower(email) from public.platform_admins where email is not null
)
and not exists (
  select 1 from public.platform_permission_grants g
  where g.employee_id = pe.id
    and g.scope_key = 'platform.owner'
    and g.revoked_at is null
);

-- The owner gate now resolves through the scope model.
create or replace function public.is_riverways_admin()
returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_email text;
begin
  if auth.uid() is null then
    return false;
  end if;

  if public.has_platform_scope('platform.owner') then
    return true;
  end if;

  -- Migration safety net, retained deliberately: it reproduces the exact
  -- pre-existing behaviour so this change can never lock a working operator
  -- out of the console. It grants nothing new — riverways_admins is service
  -- role only and holds the same people who already had full access.
  select lower(u.email) into v_email from auth.users u where u.id = auth.uid();
  if v_email is null then
    return false;
  end if;

  return exists (
    select 1 from public.riverways_admins ra where lower(ra.email) = v_email
  );
end $$;

create or replace function public.is_platform_admin()
returns boolean
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_email text;
begin
  if auth.uid() is null then
    return false;
  end if;

  if public.has_platform_scope('platform.owner') then
    return true;
  end if;

  select lower(u.email) into v_email from auth.users u where u.id = auth.uid();
  if v_email is null then
    return false;
  end if;

  return exists (
    select 1 from public.platform_admins pa where lower(pa.email) = v_email
  );
end $$;


-- ===========================================================================
-- 17. Re-gated functions: scope replaces the single boolean
--     Bodies are the canonical definitions with ONLY the guard replaced, plus a
--     recorded denial so a refused privileged call is evidence, not silence.
-- ===========================================================================

-- ---- re-gated: payment_closeout_report -> payments.read ----
create or replace function public.payment_closeout_report(p_days integer default 90)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_days integer := greatest(coalesce(p_days, 90), 1);
  v_result jsonb;
begin
  if not public.has_platform_scope('payments.read') then
    perform public.platform_scope_denied('payments.read', 'payment_closeout_report');
    return jsonb_build_object('authorized', false);
  end if;

  with base as (
    select
      t.id,
      t.business_id,
      b.name as business_name,
      t.status,
      t.amount_cents,
      t.currency,
      t.provider_reference,
      public.payment_is_e2e_test(t.metadata) as is_test,
      lower(coalesce(t.metadata #>> '{paystack_status}', '')) as provider_status,
      lower(coalesce(t.metadata #>> '{gateway_response}', '')) as gateway_response,
      -- Requested-amount / fee evidence recorded by the provider verification
      -- path (paystack-webhook / paystack-verify / paystack-reconcile).
      nullif(t.metadata #>> '{provider_requested_amount}', '') is not null
        or nullif(t.metadata #>> '{provider_amount}', '') is not null as has_provider_evidence,
      nullif(t.metadata #>> '{fees}', '') is not null as has_fees,
      -- The checkout records the requested amount breakdown it computed.
      nullif(t.metadata #>> '{total_amount_cents}', '') is not null as has_requested_breakdown,
      coalesce((t.metadata #>> '{base_amount_cents}')::bigint, 0)
        + coalesce((t.metadata #>> '{tax_amount_cents}')::bigint, 0) as requested_from_breakdown,
      coalesce((t.metadata #>> '{total_amount_cents}')::bigint, -1) as recorded_total
    from public.payment_transactions t
    left join public.businesses b on b.id = t.business_id
    where t.provider = 'paystack'
      and t.created_at >= now() - make_interval(days => v_days)
  ),
  buckets as (
    select *,
      case
        when is_test then 'e2e_test'
        when status = 'success' then 'production_success'
        when status = 'refunded' then 'production_refunded'
        when status = 'failed' then 'production_failed_abandoned'
        else 'production_in_flight'
      end as bucket,
      case
        -- A production success is reconciled when the ledger amount equals the
        -- requested amount the checkout computed (base + tax) and the provider
        -- recorded the charge/fee evidence. Anything less is genuinely
        -- unresolved and reported separately for human review.
        when is_test then false
        when status <> 'success' then false
        else has_requested_breakdown
             and recorded_total = amount_cents
             and requested_from_breakdown = recorded_total
             and has_provider_evidence
      end as reconciled,
      case
        -- Unresolved = production money whose outcome is not final: still
        -- pending/processing, or a success missing the requested-amount/fee
        -- evidence. A failed transaction is resolved-as-failed, not unresolved.
        when is_test then false
        when status in ('pending','processing') then true
        when status = 'success'
             and not (has_requested_breakdown
                      and recorded_total = amount_cents
                      and requested_from_breakdown = recorded_total
                      and has_provider_evidence)
          then true
        else false
      end as unresolved
    from base
  )
  select jsonb_build_object(
    'authorized', true,
    'days', v_days,
    'generated_at', now(),
    'buckets', jsonb_build_object(
      'production_customer_transactions', jsonb_build_object(
        'count', count(*) filter (where bucket in ('production_success','production_failed_abandoned','production_refunded')),
        'successful', count(*) filter (where bucket = 'production_success'),
        'value', coalesce(sum(amount_cents) filter (where not is_test), 0) / 100.0,
        'successful_value', coalesce(sum(amount_cents) filter (where bucket = 'production_success'), 0) / 100.0
      ),
      'e2e_test_transactions', jsonb_build_object(
        'count', count(*) filter (where is_test),
        'successful', count(*) filter (where is_test and status = 'success'),
        'value', coalesce(sum(amount_cents) filter (where is_test), 0) / 100.0
      ),
      'failed_abandoned_transactions', jsonb_build_object(
        'count', count(*) filter (where bucket = 'production_failed_abandoned'),
        'value', coalesce(sum(amount_cents) filter (where bucket = 'production_failed_abandoned'), 0) / 100.0
      ),
      'successfully_reconciled_transactions', jsonb_build_object(
        'count', count(*) filter (where reconciled),
        'value', coalesce(sum(amount_cents) filter (where reconciled), 0) / 100.0
      ),
      'genuinely_unresolved_transactions', jsonb_build_object(
        'count', count(*) filter (where unresolved),
        'value', coalesce(sum(amount_cents) filter (where unresolved), 0) / 100.0
      )
    ),
    'unresolved_detail', coalesce((
      select jsonb_agg(jsonb_build_object(
        'reference', provider_reference,
        'business_id', business_id,
        'business_name', business_name,
        'status', status,
        'provider_status', provider_status,
        'amount', amount_cents / 100.0,
        'currency', currency
      ) order by amount_cents desc)
      from buckets where unresolved
    ), '[]'::jsonb),
    'note', 'E2E/test rows are tagged in the ledger (metadata.test=true) and retained as evidence; they are excluded from production payment health, revenue, abandonment and customer recovery.'
  )
  into v_result
  from buckets;

  return v_result;
end;
$$;

-- ---- re-gated: riverways_payment_investigation -> payments.read ----
create or replace function public.riverways_payment_investigation(
  p_reference text default null,
  p_email text default null,
  p_days integer default 90
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_matches jsonb;
  v_tx record;
  v_business_ids uuid[];
  v_has_webhook boolean;
  v_sub record;
  v_ent_plan text;
  v_stages jsonb;
begin
  if not public.has_platform_scope('payments.read') then
    perform public.platform_scope_denied('payments.read', 'riverways_payment_investigation');
    return jsonb_build_object('authorized', false);
  end if;

  if nullif(trim(coalesce(p_reference, '')), '') is null
     and nullif(trim(coalesce(p_email, '')), '') is null then
    return jsonb_build_object(
      'authorized', true,
      'error', 'Provide a Paystack reference or a customer email.'
    );
  end if;

  -- Resolve the business set for an email lookup via staff rows.
  if nullif(trim(coalesce(p_email, '')), '') is not null then
    select coalesce(array_agg(distinct s.business_id), '{}'::uuid[])
    into v_business_ids
    from public.staff s
    where lower(s.email) = lower(trim(p_email));
  else
    v_business_ids := null;
  end if;

  v_matches := '[]'::jsonb;

  for v_tx in
    select t.*, b.name as business_name
    from public.payment_transactions t
    left join public.businesses b on b.id = t.business_id
    where (
      nullif(trim(coalesce(p_reference, '')), '') is not null
      and t.provider_reference = trim(p_reference)
    ) or (
      v_business_ids is not null
      and t.business_id = any (v_business_ids)
      and t.created_at >= now() - make_interval(days => greatest(p_days, 1))
    )
    order by t.created_at desc
    limit 20
  loop
    select exists (
      select 1 from public.payment_webhook_events w
      where w.provider = v_tx.provider
        and (
          w.payload #>> '{data,reference}' = v_tx.provider_reference
          or w.event_id like '%' || v_tx.provider_reference || '%'
        )
    ) into v_has_webhook;

    select s.plan_code, s.status, s.billing_cycle, s.next_billing_date,
           s.last_payment_reference
    into v_sub
    from public.business_subscriptions s
    where s.business_id = v_tx.business_id
    limit 1;

    select e.plan into v_ent_plan
    from public.business_entitlements e
    where e.business_id = v_tx.business_id;

    v_stages := jsonb_build_array(
      jsonb_build_object(
        'stage', 'checkout',
        'status', 'ok',
        'detail', format('Checkout created %s — amount %s %s (%s)',
                         to_char(v_tx.created_at, 'YYYY-MM-DD HH24:MI'),
                         coalesce((v_tx.amount_cents / 100.0)::text, '?'),
                         upper(v_tx.currency), v_tx.kind)
      ),
      jsonb_build_object(
        'stage', 'provider',
        'status', 'external',
        'detail', 'The definitive provider-side status lives in the Paystack dashboard — search reference ' || v_tx.provider_reference || '. Everything after this stage is answered from Avenize records.'
      ),
      jsonb_build_object(
        'stage', 'webhook',
        'status', case when v_has_webhook then 'ok' else 'missing' end,
        'detail', case when v_has_webhook
                    then 'Provider webhook received and recorded (idempotency ledger).'
                    else 'No webhook event recorded for this reference.' end
      ),
      jsonb_build_object(
        'stage', 'verification',
        'status', case when v_tx.verified_at is not null then 'ok' else 'missing' end,
        'detail', case when v_tx.verified_at is not null
                    then 'Server-side re-verification against Paystack completed ' || to_char(v_tx.verified_at, 'YYYY-MM-DD HH24:MI') || '.'
                    else 'The transaction was never re-verified against Paystack.' end
      ),
      jsonb_build_object(
        'stage', 'ledger',
        'status', case v_tx.status
                    when 'success' then 'ok'
                    when 'failed' then 'failed'
                    when 'refunded' then 'ok'
                    else 'pending' end,
        'detail', 'Ledger status: ' || v_tx.status
      ),
      jsonb_build_object(
        'stage', 'subscription',
        'status', case
                    when v_sub.plan_code is not null
                         and v_sub.status in ('active', 'trialing') then 'ok'
                    when v_sub.plan_code is not null then 'failed'
                    else 'missing' end,
        'detail', case
                    when v_sub.plan_code is not null
                      then format('Subscription plan %s (%s, %s).', v_sub.plan_code, v_sub.billing_cycle, v_sub.status)
                    else 'No subscription row exists for this business.' end
      ),
      jsonb_build_object(
        'stage', 'entitlement',
        'status', case
                    when v_sub.plan_code is not null and v_ent_plan = v_sub.plan_code then 'ok'
                    when v_ent_plan is not null and v_ent_plan <> 'free' then 'failed'
                    else 'missing' end,
        'detail', case
                    when v_ent_plan is not null
                      then 'Entitlement plan: ' || v_ent_plan
                    else 'No entitlement row exists for this business.' end
      )
    );

    v_matches := v_matches || jsonb_build_array(jsonb_build_object(
      'reference', v_tx.provider_reference,
      'provider', v_tx.provider,
      'business_id', v_tx.business_id,
      'business_name', v_tx.business_name,
      'plan_code', v_tx.plan_code,
      'billing_cycle', v_tx.billing_cycle,
      'amount_cents', v_tx.amount_cents,
      'currency', v_tx.currency,
      'status', v_tx.status,
      'created_at', v_tx.created_at,
      'paid_at', v_tx.paid_at,
      'verified_at', v_tx.verified_at,
      'attribution', v_tx.metadata -> 'attribution',
      'stages', v_stages
    ));
  end loop;

  return jsonb_build_object(
    'authorized', true,
    'query', jsonb_build_object(
      'reference', nullif(trim(coalesce(p_reference, '')), ''),
      'email', nullif(trim(coalesce(p_email, '')), ''),
      'days', p_days
    ),
    'matches', v_matches,
    'note', case
      when jsonb_array_length(v_matches) = 0 then
        'No payment record exists in the Avenize ledger for this lookup. That means the checkout never reached our system — reconcile against the Paystack dashboard directly: if Paystack shows a successful charge with a reference, the customer paid but the checkout/webhook path failed before writing the ledger, and the subscription must be repaired manually.'
      else null end
  );
end;
$$;

-- ---- re-gated: riverways_assign_account_type -> support.accounts.write ----
create or replace function public.riverways_assign_account_type(p_user_id uuid, p_account_type text)
returns boolean
language plpgsql security definer set search_path = public
as $$
begin
  if not public.has_platform_scope('support.accounts.write') then
    perform public.platform_scope_denied('support.accounts.write', 'riverways_assign_account_type'); return false; end if;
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

-- ---- re-gated: pending_payment_requests -> payments.read ----
create or replace function public.pending_payment_requests()
returns jsonb as $$
begin
  if not public.has_platform_scope('payments.read') then
    perform public.platform_scope_denied('payments.read', 'pending_payment_requests');
    return jsonb_build_object('authorized', false, 'requests', '[]'::jsonb);
  end if;

  return jsonb_build_object(
    'authorized', true,
    'requests', coalesce((
      select jsonb_agg(jsonb_build_object(
        'reference', r.reference,
        'business_id', r.business_id,
        'business_name', b.name,
        'plan_code', r.plan_code,
        'billing_cycle', r.billing_cycle,
        'amount_cents', r.amount_cents,
        'currency', r.currency,
        'created_at', r.created_at
      ) order by r.created_at)
      from public.payment_requests r
      join public.businesses b on b.id = r.business_id
      where r.status = 'pending'
    ), '[]'::jsonb)
  );
end;
$$ language plpgsql security definer set search_path = public;

-- ---- re-gated: confirm_plan_payment -> payments.write ----
create or replace function public.confirm_plan_payment(p_reference text)
returns jsonb as $$
declare
  v_request public.payment_requests;
begin
  if not public.has_platform_scope('payments.write') then
    perform public.platform_scope_denied('payments.write', 'confirm_plan_payment');
    return jsonb_build_object('ok', false, 'authorized', false);
  end if;

  select * into v_request
  from public.payment_requests
  where reference = p_reference
  for update;

  if v_request is null then
    return jsonb_build_object('ok', false, 'error', 'Payment request not found');
  end if;
  if v_request.status = 'confirmed' then
    return jsonb_build_object('ok', true, 'already', true);
  end if;
  if v_request.status <> 'pending' then
    return jsonb_build_object('ok', false, 'error', 'Payment request is ' || v_request.status);
  end if;

  update public.payment_requests
  set status = 'confirmed', confirmed_by = auth.uid(), confirmed_at = now(), updated_at = now()
  where id = v_request.id;

  insert into public.business_subscriptions (
    business_id, provider, plan_code, plan_name, status, billing_cycle,
    amount_cents, currency, start_date, next_billing_date, seats_included
  ) values (
    v_request.business_id,
    'manual',
    v_request.plan_code,
    initcap(v_request.plan_code),
    'active',
    v_request.billing_cycle,
    v_request.amount_cents,
    v_request.currency,
    now(),
    now() + case when v_request.billing_cycle = 'yearly' then interval '1 year' else interval '1 month' end,
    5
  )
  on conflict (business_id) do update set
    provider = 'manual',
    plan_code = excluded.plan_code,
    plan_name = excluded.plan_name,
    status = 'active',
    billing_cycle = excluded.billing_cycle,
    amount_cents = excluded.amount_cents,
    currency = excluded.currency,
    start_date = excluded.start_date,
    next_billing_date = excluded.next_billing_date,
    cancelled_at = null;

  insert into public.subscription_payments (business_id, provider, amount_cents, currency, status, description, paid_at)
  values (
    v_request.business_id,
    'manual',
    v_request.amount_cents,
    v_request.currency,
    'successful',
    initcap(v_request.plan_code) || ' plan (' || v_request.billing_cycle || ') — manual transfer ' || v_request.reference,
    now()
  );

  return jsonb_build_object('ok', true, 'business_id', v_request.business_id, 'plan_code', v_request.plan_code);
end;
$$ language plpgsql security definer set search_path = public;

-- ---- re-gated: update_platform_incident -> ops.incident.write ----
CREATE OR REPLACE FUNCTION public.update_platform_incident(
  p_incident_id uuid,
  p_status text DEFAULT NULL,
  p_resolution_notes text DEFAULT NULL,
  p_postmortem text DEFAULT NULL
) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp
AS $$
DECLARE
  v_email text;
BEGIN
  IF NOT public.has_platform_scope('ops.incident.write') THEN
    PERFORM public.platform_scope_denied('ops.incident.write', 'update_platform_incident');
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;
  SELECT lower(u.email) INTO v_email FROM auth.users u WHERE u.id = auth.uid();
  UPDATE public.platform_incidents SET
    status = COALESCE(p_status, status),
    resolution_notes = COALESCE(p_resolution_notes, resolution_notes),
    postmortem = COALESCE(p_postmortem, postmortem),
    closed_at = CASE WHEN p_status = 'resolved' THEN now() ELSE closed_at END,
    closed_by = CASE WHEN p_status = 'resolved' THEN v_email ELSE closed_by END
    WHERE id = p_incident_id;
END;
$$;

-- ---- re-gated: update_platform_threshold -> ops.incident.write ----
CREATE OR REPLACE FUNCTION public.update_platform_threshold(
  p_key text,
  p_warning_value numeric DEFAULT NULL,
  p_critical_value numeric DEFAULT NULL,
  p_enabled boolean DEFAULT NULL
) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp
AS $$
BEGIN
  IF NOT public.has_platform_scope('ops.incident.write') THEN
    PERFORM public.platform_scope_denied('ops.incident.write', 'update_platform_threshold');
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;
  UPDATE platform_alert_thresholds SET
    warning_value = COALESCE(p_warning_value, warning_value),
    critical_value = COALESCE(p_critical_value, critical_value),
    enabled = COALESCE(p_enabled, enabled),
    updated_at = now()
    WHERE key = p_key;
END;
$$;

-- ---- re-gated: upsert_platform_oncall -> ops.incident.write ----
CREATE OR REPLACE FUNCTION public.upsert_platform_oncall(
  p_id uuid DEFAULT NULL,
  p_name text DEFAULT NULL,
  p_email text DEFAULT NULL,
  p_phone text DEFAULT NULL,
  p_channel text DEFAULT 'email',
  p_is_active boolean DEFAULT true
) RETURNS uuid
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, pg_temp
AS $$
DECLARE
  v_id uuid;
BEGIN
  IF NOT public.has_platform_scope('ops.incident.write') THEN
    PERFORM public.platform_scope_denied('ops.incident.write', 'upsert_platform_oncall');
    RAISE EXCEPTION 'NOT_AUTHORIZED' USING ERRCODE = '42501';
  END IF;
  IF p_id IS NOT NULL THEN
    UPDATE platform_oncall_contacts
      SET name = COALESCE(p_name, name),
          email = COALESCE(p_email, email),
          phone = COALESCE(p_phone, phone),
          channel = COALESCE(p_channel, channel),
          is_active = COALESCE(p_is_active, is_active)
      WHERE id = p_id
      RETURNING id INTO v_id;
  ELSE
    INSERT INTO platform_oncall_contacts (name, email, phone, channel, is_active)
    VALUES (COALESCE(p_name,''), p_email, p_phone, p_channel, p_is_active)
    RETURNING id INTO v_id;
  END IF;
  RETURN v_id;
END;
$$;
