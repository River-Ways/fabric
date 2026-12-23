-- ===========================================================================
-- Stage 2 — Workforce Panel + Delegated Console
--
-- Builds on 20261223120000_platform_workforce_authority.sql (Stage 1), which is
-- unchanged. Stage 1 made authority attributable, revocable and expiring. This
-- migration makes it VISIBLE and USABLE without widening it:
--
--   * the Workforce Panel needs to read history, not only live state;
--   * a delegated employee needs a workspace that shows their own work and only
--     the operations their grants allow;
--   * a department manager needs their own department's work and nothing else.
--
-- Authority rules held here:
--   * every function re-checks its scope AT EXECUTION, not at page load;
--   * reads that lack the scope return {authorized:false} and no payload;
--   * mutations that lack the scope raise 42501 after recording the refusal;
--   * being a department head is NOT a scope. Headship grants visibility of one
--     department's work and never any platform authority;
--   * an employee may read their own authority (that is how they see what they
--     hold) but never anyone else's without workforce.manage;
--   * nothing here creates a platform owner.
--
-- Idempotent: CREATE OR REPLACE / ADD COLUMN IF NOT EXISTS throughout.
-- ===========================================================================

-- ---------------------------------------------------------------------------
-- 1. Department headship
--    "Department manager" is a real relationship, not a permission. It is a
--    column so it is reviewable, revocable and auditable — never inferred from
--    a job title.
-- ---------------------------------------------------------------------------
alter table public.platform_departments
  add column if not exists head_employee_id uuid
    references public.platform_employees(id) on delete set null;

comment on column public.platform_departments.head_employee_id is
  'The department manager. Grants visibility of that department''s work only. It confers no platform scope.';

-- ---------------------------------------------------------------------------
-- 2. Internal helpers
--    Deliberately not client-callable (see the Stage 2 closure migration). They
--    exist so the rules below are stated once instead of copied into every
--    function, which is how rules drift apart.
-- ---------------------------------------------------------------------------
create or replace function public.platform_employee_is_active(p_employee_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.platform_employees e
    where e.id = p_employee_id
      and e.employment_status = 'active'
      and e.offboarded_at is null
  );
$$;

create or replace function public.platform_heads_department(p_department_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select exists (
    select 1 from public.platform_departments d
    where d.id = p_department_id
      and d.head_employee_id is not null
      and d.head_employee_id = public.platform_current_employee()
  );
$$;

-- Supervisor = holds workforce.manage, or is head of the assignment's
-- department. Headship is evaluated separately from the scope so a department
-- manager who holds no scope still cannot reach any scoped operation.
create or replace function public.platform_supervises_department(p_department_id uuid)
returns boolean
language sql
stable
security definer
set search_path = public
as $$
  select public.has_platform_scope('workforce.manage')
      or public.platform_heads_department(p_department_id);
$$;

-- ===========================================================================
-- 3. Workforce Panel — read
-- ===========================================================================

-- The panel's single load. Live authority AND the review signals an operator
-- needs: unlinked identities, expiring grants, open work, pending approvals.
create or replace function public.platform_workforce_directory()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_out jsonb;
begin
  if not public.has_platform_scope('workforce.manage') then
    return jsonb_build_object('authorized', false);
  end if;

  select jsonb_build_object(
    'authorized', true,
    'departments', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', d.id, 'key', d.key, 'name', d.name, 'description', d.description,
        'is_active', d.is_active,
        'head_employee_id', d.head_employee_id,
        'head_email', (select e.work_email from public.platform_employees e where e.id = d.head_employee_id),
        'headcount', (
          select count(*) from public.platform_employees e2
          where e2.department_id = d.id and e2.employment_status = 'active'
        )
      ) order by d.key)
      from public.platform_departments d
    ), '[]'::jsonb),
    'employees', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', e.id,
        'work_email', e.work_email,
        'full_name', e.full_name,
        'position', e.position,
        'department_id', e.department_id,
        'department_key', d.key,
        'department_name', d.name,
        'manager_id', e.manager_id,
        'manager_email', (select m.work_email from public.platform_employees m where m.id = e.manager_id),
        'employment_status', e.employment_status,
        'onboarding_status', e.onboarding_status,
        'start_date', e.start_date,
        'offboarded_at', e.offboarded_at,
        -- An employee whose work email has no account yet cannot sign in, so a
        -- grant to them is real authority nobody can use. Surfaced, not hidden.
        'has_identity', e.user_id is not null,
        'live_scopes', coalesce((
          select jsonb_agg(g.scope_key order by g.scope_key)
          from public.platform_permission_grants g
          where g.employee_id = e.id and g.revoked_at is null
            and (g.expires_at is null or g.expires_at > now())
        ), '[]'::jsonb),
        'expired_grants', (
          select count(*) from public.platform_permission_grants g
          where g.employee_id = e.id and g.revoked_at is null
            and g.expires_at is not null and g.expires_at <= now()
        ),
        'open_assignments', (
          select count(*) from public.platform_work_assignments w
          where w.assignee_id = e.id
            and w.status in ('assigned','in_progress','blocked','submitted')
        ),
        'overdue_assignments', (
          select count(*) from public.platform_work_assignments w
          where w.assignee_id = e.id
            and w.status in ('assigned','in_progress','blocked','submitted')
            and w.due_at is not null and w.due_at < now()
        )
      ) order by e.work_email)
      from public.platform_employees e
      left join public.platform_departments d on d.id = e.department_id
    ), '[]'::jsonb),
    'scopes', coalesce((
      select jsonb_agg(jsonb_build_object(
        'scope_key', c.scope_key, 'category', c.category,
        'description', c.description, 'owner_only', c.owner_only
      ) order by c.category, c.scope_key)
      from public.platform_scope_catalog() c
    ), '[]'::jsonb),
    'expiring_within_30d', coalesce((
      select jsonb_agg(jsonb_build_object(
        'grant_id', g.id, 'employee_id', g.employee_id,
        'employee_email', e.work_email,
        'scope_key', g.scope_key, 'expires_at', g.expires_at
      ) order by g.expires_at)
      from public.platform_permission_grants g
      join public.platform_employees e on e.id = g.employee_id
      where g.revoked_at is null and g.expires_at is not null
        and g.expires_at > now() and g.expires_at < now() + interval '30 days'
    ), '[]'::jsonb),
    'awaiting_approval', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', w.id, 'title', w.title, 'assignee_email', e.work_email,
        'department_key', d.key, 'submitted_at', w.updated_at, 'due_at', w.due_at
      ) order by w.updated_at)
      from public.platform_work_assignments w
      left join public.platform_employees e on e.id = w.assignee_id
      left join public.platform_departments d on d.id = w.department_id
      where w.status = 'submitted'
    ), '[]'::jsonb)
  ) into v_out;

  return v_out;
end $$;

comment on function public.platform_workforce_directory() is
  'Workforce Panel load. Requires workforce.manage; returns {authorized:false} and no payload otherwise.';

-- One employee's full history: authority (including expired and revoked),
-- work, and audit evidence. An employee may read their OWN record without
-- workforce.manage — that is how a delegate sees what they hold and why.
create or replace function public.platform_employee_detail(p_employee_id uuid)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_manager boolean := public.has_platform_scope('workforce.manage');
  v_self    boolean := (p_employee_id is not null and p_employee_id = public.platform_current_employee());
  v_out     jsonb;
begin
  if not (v_manager or v_self) then
    return jsonb_build_object('authorized', false);
  end if;
  if not exists (select 1 from public.platform_employees e where e.id = p_employee_id) then
    return jsonb_build_object('authorized', true, 'found', false);
  end if;

  select jsonb_build_object(
    'authorized', true,
    'found', true,
    'can_manage', v_manager,
    'employee', (
      select jsonb_build_object(
        'id', e.id, 'work_email', e.work_email, 'full_name', e.full_name,
        'position', e.position, 'department_id', e.department_id,
        'department_key', d.key, 'department_name', d.name,
        'manager_id', e.manager_id,
        'manager_email', (select m.work_email from public.platform_employees m where m.id = e.manager_id),
        'employment_status', e.employment_status,
        'onboarding_status', e.onboarding_status,
        'start_date', e.start_date,
        'suspended_at', e.suspended_at,
        'offboarded_at', e.offboarded_at,
        'has_identity', e.user_id is not null,
        'created_at', e.created_at
      )
      from public.platform_employees e
      left join public.platform_departments d on d.id = e.department_id
      where e.id = p_employee_id
    ),
    -- Headship is shown because it explains what they can SEE, not what they hold.
    'heads_departments', coalesce((
      select jsonb_agg(jsonb_build_object('id', d.id, 'key', d.key, 'name', d.name) order by d.key)
      from public.platform_departments d where d.head_employee_id = p_employee_id
    ), '[]'::jsonb),
    -- Every grant, including expired and revoked: the authority history.
    'grants', coalesce((
      select jsonb_agg(jsonb_build_object(
        'grant_id', g.id, 'scope_key', g.scope_key, 'reason', g.reason,
        'granted_at', g.granted_at, 'granted_by_email', g.granted_by_email,
        'expires_at', g.expires_at, 'revoked_at', g.revoked_at,
        'state', case
          when g.revoked_at is not null then 'revoked'
          when g.expires_at is not null and g.expires_at <= now() then 'expired'
          else 'live' end
      ) order by g.granted_at desc)
      from public.platform_permission_grants g
      where g.employee_id = p_employee_id
    ), '[]'::jsonb),
    'assignments', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', w.id, 'title', w.title, 'status', w.status, 'priority', w.priority,
        'due_at', w.due_at, 'required_scope', w.required_scope,
        'deliverable', w.deliverable, 'completion_criteria', w.completion_criteria,
        'approval_required', w.approval_required, 'evidence', w.evidence,
        'blocker_reason', w.blocker_reason,
        'department_key', d.key, 'created_at', w.created_at, 'updated_at', w.updated_at
      ) order by w.created_at desc)
      from public.platform_work_assignments w
      left join public.platform_departments d on d.id = w.department_id
      where w.assignee_id = p_employee_id
    ), '[]'::jsonb),
    'audit', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', a.id, 'occurred_at', a.occurred_at, 'action', a.action,
        'actor_email', a.actor_email, 'target_type', a.target_type,
        'target_id', a.target_id, 'reason', a.reason, 'outcome', a.outcome,
        'before_values', a.before_values, 'after_values', a.after_values
      ) order by a.occurred_at desc)
      from (
        select * from public.platform_admin_audit
        where target_id = p_employee_id::text
           or actor_id = p_employee_id
        order by occurred_at desc limit 100
      ) a
    ), '[]'::jsonb)
  ) into v_out;

  return v_out;
end $$;

comment on function public.platform_employee_detail(uuid) is
  'One employee''s authority, work and audit history. workforce.manage may read anyone; an employee may read only themselves.';
-- ===========================================================================
-- 4. Workforce Panel — mutations
-- ===========================================================================

-- Department, position and manager. Separate from grants on purpose: reporting
-- structure is not authority and must never become a path to it.
create or replace function public.platform_set_employee_profile(
  p_employee_id    uuid,
  p_department_key text default null,
  p_position       text default null,
  p_manager_id     uuid default null
)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  v_dept    uuid;
  v_target  record;
  v_before  jsonb;
  v_cycle   boolean := false;
  v_cursor  uuid;
  v_hops    int := 0;
begin
  if not public.has_platform_scope('workforce.manage') then
    perform public.platform_scope_denied('workforce.manage', 'platform_set_employee_profile');
    raise exception 'NOT_AUTHORIZED' using errcode = '42501';
  end if;

  select * into v_target from public.platform_employees e where e.id = p_employee_id;
  if v_target.id is null then
    raise exception 'EMPLOYEE_NOT_FOUND' using errcode = '22023';
  end if;

  if p_department_key is not null and btrim(p_department_key) <> '' then
    select id into v_dept from public.platform_departments
     where key = lower(btrim(p_department_key)) and is_active;
    if v_dept is null then
      raise exception 'UNKNOWN_DEPARTMENT' using errcode = '22023';
    end if;
  end if;

  if p_manager_id is not null then
    if p_manager_id = p_employee_id then
      raise exception 'SELF_MANAGER' using errcode = '22023';
    end if;
    if not public.platform_employee_is_active(p_manager_id) then
      raise exception 'MANAGER_NOT_ACTIVE' using errcode = '22023';
    end if;
    -- Refuse a reporting cycle: walk up from the proposed manager.
    v_cursor := p_manager_id;
    while v_cursor is not null and v_hops < 20 loop
      if v_cursor = p_employee_id then
        v_cycle := true;
        exit;
      end if;
      select e.manager_id into v_cursor from public.platform_employees e where e.id = v_cursor;
      v_hops := v_hops + 1;
    end loop;
    if v_cycle then
      raise exception 'MANAGER_CYCLE' using errcode = '22023';
    end if;
  end if;

  v_before := jsonb_build_object(
    'department_id', v_target.department_id,
    'position', v_target.position,
    'manager_id', v_target.manager_id
  );

  update public.platform_employees
     set department_id = coalesce(v_dept, department_id),
         position      = coalesce(nullif(btrim(coalesce(p_position, '')), ''), position),
         manager_id    = coalesce(p_manager_id, manager_id),
         updated_at    = now()
   where id = p_employee_id;

  perform public.record_platform_admin_audit(
    p_action      => 'workforce.employee.profile',
    p_target_type => 'platform_employee',
    p_target_id   => p_employee_id::text,
    p_before      => v_before,
    p_after       => jsonb_build_object('department_key', p_department_key,
                                        'position', p_position, 'manager_id', p_manager_id),
    p_reason      => 'reporting structure updated',
    p_scope       => 'workforce.manage'
  );

  return true;
end $$;

create or replace function public.platform_department_upsert(
  p_key              text,
  p_name             text,
  p_description      text default null,
  p_head_employee_id uuid default null,
  p_is_active        boolean default true
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_key    text := lower(btrim(coalesce(p_key, '')));
  v_id     uuid;
  v_before jsonb;
begin
  if not public.has_platform_scope('workforce.manage') then
    perform public.platform_scope_denied('workforce.manage', 'platform_department_upsert');
    raise exception 'NOT_AUTHORIZED' using errcode = '42501';
  end if;

  if v_key !~ '^[a-z][a-z0-9_]{1,40}$' then
    raise exception 'INVALID_DEPARTMENT_KEY' using errcode = '22023';
  end if;
  if char_length(btrim(coalesce(p_name, ''))) < 2 then
    raise exception 'DEPARTMENT_NAME_REQUIRED' using errcode = '22023';
  end if;
  if p_head_employee_id is not null
     and not public.platform_employee_is_active(p_head_employee_id) then
    raise exception 'HEAD_NOT_ACTIVE' using errcode = '22023';
  end if;

  select jsonb_build_object('name', d.name, 'is_active', d.is_active,
                            'head_employee_id', d.head_employee_id)
    into v_before
    from public.platform_departments d where d.key = v_key;

  insert into public.platform_departments as d (key, name, description, head_employee_id, is_active)
  values (v_key, btrim(p_name), nullif(btrim(coalesce(p_description, '')), ''),
          p_head_employee_id, coalesce(p_is_active, true))
  on conflict (key) do update
    set name = excluded.name,
        description = coalesce(excluded.description, d.description),
        head_employee_id = coalesce(excluded.head_employee_id, d.head_employee_id),
        is_active = excluded.is_active,
        updated_at = now()
  returning d.id into v_id;

  perform public.record_platform_admin_audit(
    p_action      => 'workforce.department.upsert',
    p_target_type => 'platform_department',
    p_target_id   => v_id::text,
    p_before      => v_before,
    p_after       => jsonb_build_object('key', v_key, 'name', p_name,
                                        'head_employee_id', p_head_employee_id,
                                        'is_active', p_is_active),
    p_reason      => 'department configuration changed',
    p_scope       => 'workforce.manage'
  );

  return v_id;
end $$;

create or replace function public.platform_assignment_create(
  p_title               text,
  p_description         text default null,
  p_assignee_id         uuid default null,
  p_department_key      text default null,
  p_priority            text default 'medium',
  p_due_at              timestamptz default null,
  p_required_scope      text default null,
  p_deliverable         text default null,
  p_completion_criteria text default null,
  p_approval_required   boolean default false,
  p_linked_type         text default null,
  p_linked_id           text default null
)
returns uuid
language plpgsql
security definer
set search_path = public
as $$
declare
  v_dept   uuid;
  v_scope  text := nullif(lower(btrim(coalesce(p_required_scope, ''))), '');
  v_actor  uuid := public.platform_current_employee();
  v_id     uuid;
begin
  if not public.has_platform_scope('workforce.manage') then
    perform public.platform_scope_denied('workforce.manage', 'platform_assignment_create');
    raise exception 'NOT_AUTHORIZED' using errcode = '42501';
  end if;

  if char_length(btrim(coalesce(p_title, ''))) < 3 then
    raise exception 'TITLE_REQUIRED' using errcode = '22023';
  end if;

  if p_assignee_id is not null and not public.platform_employee_is_active(p_assignee_id) then
    raise exception 'ASSIGNEE_NOT_ACTIVE' using errcode = '22023';
  end if;

  if p_department_key is not null and btrim(p_department_key) <> '' then
    select id into v_dept from public.platform_departments
     where key = lower(btrim(p_department_key));
    if v_dept is null then
      raise exception 'UNKNOWN_DEPARTMENT' using errcode = '22023';
    end if;
  end if;

  -- The required scope must be a real scope. Recording a misspelled scope would
  -- make the work permanently unactionable without saying so.
  if v_scope is not null
     and not exists (select 1 from public.platform_scope_catalog() c where c.scope_key = v_scope) then
    raise exception 'UNKNOWN_REQUIRED_SCOPE' using errcode = '22023';
  end if;

  insert into public.platform_work_assignments
    (title, description, department_id, assignee_id, created_by, priority, due_at,
     linked_type, linked_id, required_scope, deliverable, completion_criteria,
     approval_required)
  values
    (btrim(p_title), nullif(btrim(coalesce(p_description, '')), ''), v_dept,
     p_assignee_id, v_actor, coalesce(p_priority, 'medium'), p_due_at,
     coalesce(p_linked_type, 'none'), p_linked_id, v_scope,
     nullif(btrim(coalesce(p_deliverable, '')), ''),
     nullif(btrim(coalesce(p_completion_criteria, '')), ''),
     coalesce(p_approval_required, false))
  returning id into v_id;

  perform public.record_platform_admin_audit(
    p_action      => 'workforce.assignment.create',
    p_target_type => 'platform_assignment',
    p_target_id   => v_id::text,
    p_after       => jsonb_build_object('title', p_title, 'assignee_id', p_assignee_id,
                                        'required_scope', v_scope,
                                        'approval_required', p_approval_required),
    p_reason      => 'work assigned',
    p_scope       => 'workforce.manage'
  );

  return v_id;
end $$;

create or replace function public.platform_assignment_reassign(
  p_assignment_id uuid,
  p_assignee_id   uuid,
  p_reason        text
)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  v_before uuid;
begin
  if not public.has_platform_scope('workforce.manage') then
    perform public.platform_scope_denied('workforce.manage', 'platform_assignment_reassign');
    raise exception 'NOT_AUTHORIZED' using errcode = '42501';
  end if;
  if char_length(btrim(coalesce(p_reason, ''))) < 3 then
    raise exception 'REASON_REQUIRED' using errcode = '22023';
  end if;
  if p_assignee_id is not null and not public.platform_employee_is_active(p_assignee_id) then
    raise exception 'ASSIGNEE_NOT_ACTIVE' using errcode = '22023';
  end if;

  select w.assignee_id into v_before from public.platform_work_assignments w
   where w.id = p_assignment_id;
  if not found then
    raise exception 'ASSIGNMENT_NOT_FOUND' using errcode = '22023';
  end if;

  update public.platform_work_assignments
     set assignee_id = p_assignee_id, updated_at = now()
   where id = p_assignment_id;

  perform public.record_platform_admin_audit(
    p_action      => 'workforce.assignment.reassign',
    p_target_type => 'platform_assignment',
    p_target_id   => p_assignment_id::text,
    p_before      => jsonb_build_object('assignee_id', v_before),
    p_after       => jsonb_build_object('assignee_id', p_assignee_id),
    p_reason      => btrim(p_reason),
    p_scope       => 'workforce.manage'
  );

  return true;
end $$;

-- Reinstatement. Suspension is reversible; offboarding is not — a rehire gets
-- a new record, so the old history stays attached to the old employment.
-- Reinstating restores the employee, NOT their revoked or expired grants: those
-- remain revoked/expired, which is what a revocation is supposed to mean.
create or replace function public.platform_reactivate_employee(
  p_employee_id uuid,
  p_reason      text
)
returns boolean
language plpgsql
security definer
set search_path = public
as $$
declare
  v_target record;
  v_reason text := btrim(coalesce(p_reason, ''));
begin
  if not public.has_platform_scope('workforce.manage') then
    perform public.platform_scope_denied('workforce.manage', 'platform_reactivate_employee');
    raise exception 'NOT_AUTHORIZED' using errcode = '42501';
  end if;
  if char_length(v_reason) < 3 then
    raise exception 'REASON_REQUIRED' using errcode = '22023';
  end if;

  select * into v_target from public.platform_employees e where e.id = p_employee_id;
  if v_target.id is null then
    raise exception 'EMPLOYEE_NOT_FOUND' using errcode = '22023';
  end if;
  if v_target.employment_status = 'offboarded' then
    raise exception 'OFFBOARDING_IS_FINAL' using errcode = '22023';
  end if;
  if v_target.employment_status <> 'suspended' then
    raise exception 'NOT_SUSPENDED' using errcode = '22023';
  end if;

  update public.platform_employees
     set employment_status = 'active',
         suspended_at = null,
         updated_at = now()
   where id = p_employee_id;

  perform public.record_platform_admin_audit(
    p_action      => 'workforce.employee.reactivate',
    p_target_type => 'platform_employee',
    p_target_id   => p_employee_id::text,
    p_before      => jsonb_build_object('employment_status', v_target.employment_status),
    p_after       => jsonb_build_object('employment_status', 'active'),
    p_reason      => v_reason,
    p_scope       => 'workforce.manage'
  );

  return true;
end $$;

-- Progress is the assignee's job. Approval, closing and cancellation belong to
-- a supervisor. The transition table is explicit so an unstoppable status
-- change cannot be invented by a client.
create or replace function public.platform_assignment_update(
  p_assignment_id  uuid,
  p_status         text,
  p_evidence       text default null,
  p_blocker_reason text default null
)
returns jsonb
language plpgsql
security definer
set search_path = public
as $$
declare
  v_target     record;
  v_status     text := lower(btrim(coalesce(p_status, '')));
  v_me         uuid := public.platform_current_employee();
  v_assignee   boolean;
  v_supervisor boolean;
  v_from       text;
  v_allowed    boolean := false;
begin
  select * into v_target from public.platform_work_assignments w where w.id = p_assignment_id;
  if v_target.id is null then
    raise exception 'ASSIGNMENT_NOT_FOUND' using errcode = '22023';
  end if;

  v_assignee   := (v_me is not null and v_target.assignee_id = v_me);
  v_supervisor := public.platform_supervises_department(v_target.department_id);
  v_from       := v_target.status;

  if not (v_assignee or v_supervisor) then
    perform public.platform_scope_denied('workforce.manage', 'platform_assignment_update');
    raise exception 'NOT_AUTHORIZED' using errcode = '42501';
  end if;

  -- Assignee transitions: start, pause for a blocker, hand in.
  v_allowed := v_assignee and (
       (v_from = 'assigned'    and v_status = 'in_progress')
    or (v_from = 'in_progress' and v_status in ('blocked','submitted'))
    or (v_from = 'blocked'     and v_status = 'in_progress')
  );

  -- Supervisor transitions: approve, send back, close, cancel.
  v_allowed := v_allowed or (v_supervisor and (
       (v_from = 'submitted'   and v_status in ('approved','rejected','cancelled'))
    or (v_from = 'rejected'    and v_status = 'assigned')
    or (v_from = 'approved'    and v_status = 'closed')
    or (v_from in ('assigned','in_progress','blocked') and v_status = 'cancelled')
  ));

  if not v_allowed then
    raise exception 'INVALID_TRANSITION:%->%', v_from, v_status using errcode = '22023';
  end if;

  update public.platform_work_assignments
     set status         = v_status,
         evidence       = coalesce(nullif(btrim(coalesce(p_evidence, '')), ''), evidence),
         blocker_reason = coalesce(nullif(btrim(coalesce(p_blocker_reason, '')), ''), blocker_reason),
         approved_by    = case when v_status = 'approved' and v_supervisor then v_me else approved_by end,
         approved_at    = case when v_status = 'approved' and v_supervisor then now() else approved_at end,
         closed_at      = case when v_status in ('closed','cancelled') then now() else closed_at end,
         updated_at     = now()
   where id = p_assignment_id;

  perform public.record_platform_admin_audit(
    p_action      => 'workforce.assignment.status',
    p_target_type => 'platform_assignment',
    p_target_id   => p_assignment_id::text,
    p_before      => jsonb_build_object('status', v_from),
    p_after       => jsonb_build_object('status', v_status,
                                        'evidence', nullif(btrim(coalesce(p_evidence, '')), '')),
    p_reason      => case when v_assignee then 'assignee progress update'
                          else 'supervisor decision' end,
    p_scope       => case when v_assignee then null else 'workforce.manage' end
  );

  return jsonb_build_object('ok', true, 'status', v_status);
end $$;

comment on function public.platform_assignment_update(uuid, text, text, text) is
  'Assignees advance their own work. Only a supervisor approves, closes or cancels. Authority is re-checked here, not at page load.';
-- ===========================================================================
-- 5. Delegated workspace
--    The employee's own view. Deny by default: no active employee row means no
--    workspace at all, and the panel list is derived SERVER-SIDE from live
--    grants. A client cannot ask for a panel it does not hold — it is never
--    sent the data, and every panel RPC re-checks its own scope.
-- ===========================================================================
create or replace function public.platform_my_workspace()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_me    uuid := public.platform_current_employee();
  v_row   record;
  v_panels jsonb := '[]'::jsonb;
  v_out   jsonb;
begin
  if v_me is null then
    return jsonb_build_object('authorized', false);
  end if;

  select e.*, d.key as dept_key, d.name as dept_name
    into v_row
    from public.platform_employees e
    left join public.platform_departments d on d.id = e.department_id
   where e.id = v_me;

  -- Panels are derived from scopes, never from a client-supplied list.
  if public.has_platform_scope('workforce.manage') then
    v_panels := v_panels || jsonb_build_array(jsonb_build_object(
      'key','workforce','label','Workforce','scope','workforce.manage','can_write',true));
  end if;
  if public.has_platform_scope('payments.read') then
    v_panels := v_panels || jsonb_build_array(jsonb_build_object(
      'key','payments','label','Payments','scope','payments.read',
      'can_write', public.has_platform_scope('payments.write')));
  end if;
  if public.has_platform_scope('support.accounts.read') then
    v_panels := v_panels || jsonb_build_array(jsonb_build_object(
      'key','support','label','Support','scope','support.accounts.read',
      'can_write', public.has_platform_scope('support.accounts.write')));
  end if;
  if public.has_platform_scope('ops.read') then
    v_panels := v_panels || jsonb_build_array(jsonb_build_object(
      'key','operations','label','Operations','scope','ops.read',
      'can_write', public.has_platform_scope('ops.incident.write')));
  end if;
  if public.has_platform_scope('security.read') then
    v_panels := v_panels || jsonb_build_array(jsonb_build_object(
      'key','security','label','Security','scope','security.read','can_write',false));
  end if;
  if public.has_platform_scope('analytics.read') then
    v_panels := v_panels || jsonb_build_array(jsonb_build_object(
      'key','analytics','label','Analytics','scope','analytics.read','can_write',false));
  end if;
  if public.has_platform_scope('platform.audit.read') then
    v_panels := v_panels || jsonb_build_array(jsonb_build_object(
      'key','audit','label','Audit trail','scope','platform.audit.read','can_write',false));
  end if;

  select jsonb_build_object(
    'authorized', true,
    'is_owner', public.has_platform_scope('platform.owner'),
    'me', jsonb_build_object(
      'id', v_row.id,
      'work_email', v_row.work_email,
      'full_name', v_row.full_name,
      'position', v_row.position,
      'department_key', v_row.dept_key,
      'department_name', v_row.dept_name,
      'employment_status', v_row.employment_status,
      'onboarding_status', v_row.onboarding_status
    ),
    'scopes', coalesce((
      select jsonb_agg(jsonb_build_object(
        'grant_id', g.id, 'scope_key', g.scope_key, 'reason', g.reason,
        'granted_at', g.granted_at, 'granted_by_email', g.granted_by_email,
        'expires_at', g.expires_at)
        order by g.scope_key)
      from public.platform_permission_grants g
      where g.employee_id = v_me and g.revoked_at is null
        and (g.expires_at is null or g.expires_at > now())
    ), '[]'::jsonb),
    'heads_departments', coalesce((
      select jsonb_agg(jsonb_build_object('key', d.key, 'name', d.name) order by d.key)
      from public.platform_departments d where d.head_employee_id = v_me
    ), '[]'::jsonb),
    'panels', v_panels,
    'my_assignments', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', w.id, 'title', w.title, 'description', w.description,
        'status', w.status, 'priority', w.priority, 'due_at', w.due_at,
        'required_scope', w.required_scope,
        'deliverable', w.deliverable, 'completion_criteria', w.completion_criteria,
        'approval_required', w.approval_required,
        'evidence', w.evidence, 'blocker_reason', w.blocker_reason,
        'department_key', d.key,
        -- Whether the work is actionable by ME right now. The assignment never
        -- grants the scope it needs; this simply states the truth up front.
        'can_act', (w.required_scope is null or public.has_platform_scope(w.required_scope)),
        'created_at', w.created_at, 'updated_at', w.updated_at
      ) order by
        case w.priority when 'critical' then 0 when 'high' then 1
                        when 'medium' then 2 else 3 end,
        w.due_at nulls last)
      from public.platform_work_assignments w
      left join public.platform_departments d on d.id = w.department_id
      where w.assignee_id = v_me
        and w.status in ('assigned','in_progress','blocked','submitted','rejected')
    ), '[]'::jsonb),
    -- A department head sees their department's work. This is visibility of
    -- work, not authority over any operation.
    'department_work', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', w.id, 'title', w.title, 'status', w.status, 'priority', w.priority,
        'due_at', w.due_at, 'assignee_email', e2.work_email,
        'department_key', d.key, 'updated_at', w.updated_at
      ) order by w.due_at nulls last)
      from public.platform_work_assignments w
      join public.platform_departments d on d.id = w.department_id
      left join public.platform_employees e2 on e2.id = w.assignee_id
      where d.head_employee_id = v_me
        and w.status in ('assigned','in_progress','blocked','submitted')
    ), '[]'::jsonb),
    'counts', jsonb_build_object(
      'my_open', (
        select count(*) from public.platform_work_assignments w
        where w.assignee_id = v_me
          and w.status in ('assigned','in_progress','blocked','submitted','rejected')
      ),
      'my_overdue', (
        select count(*) from public.platform_work_assignments w
        where w.assignee_id = v_me
          and w.status in ('assigned','in_progress','blocked','submitted')
          and w.due_at is not null and w.due_at < now()
      ),
      'awaiting_my_approval', (
        select count(*) from public.platform_work_assignments w
        join public.platform_departments d2 on d2.id = w.department_id
        where w.status = 'submitted'
          and (d2.head_employee_id = v_me or public.has_platform_scope('workforce.manage'))
      )
    )
  ) into v_out;

  return v_out;
end $$;

comment on function public.platform_my_workspace() is
  'The delegated workspace payload. The permitted panel list is derived server-side from live grants; a revoked or expired grant removes its panel on the next call.';

-- A department head's view of their own department. Explicitly NOT a scope.
create or replace function public.platform_department_work(p_department_key text)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_dept record;
  v_me   uuid := public.platform_current_employee();
begin
  select * into v_dept from public.platform_departments d
   where d.key = lower(btrim(coalesce(p_department_key, '')));

  if v_dept.id is null then
    return jsonb_build_object('authorized', false);
  end if;

  if not (public.has_platform_scope('workforce.manage') or v_dept.head_employee_id = v_me) then
    return jsonb_build_object('authorized', false);
  end if;

  return jsonb_build_object(
    'authorized', true,
    'department', jsonb_build_object('id', v_dept.id, 'key', v_dept.key,
                                     'name', v_dept.name, 'description', v_dept.description),
    'assignments', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', w.id, 'title', w.title, 'status', w.status, 'priority', w.priority,
        'due_at', w.due_at, 'assignee_email', e.work_email,
        'required_scope', w.required_scope,
        'approval_required', w.approval_required,
        'evidence', w.evidence, 'blocker_reason', w.blocker_reason,
        'updated_at', w.updated_at
      ) order by w.due_at nulls last)
      from public.platform_work_assignments w
      left join public.platform_employees e on e.id = w.assignee_id
      where w.department_id = v_dept.id
    ), '[]'::jsonb)
  );
end $$;

-- ===========================================================================
-- 6. Delegated operational panels
--    Each is a read view over the same operational tables the owner console
--    reads, narrowed to what the scope is for. Aggregates and operational
--    facts only — never another tenant's customer content.
-- ===========================================================================
create or replace function public.platform_operations_overview()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not public.has_platform_scope('ops.read') then
    return jsonb_build_object('authorized', false);
  end if;

  return jsonb_build_object(
    'authorized', true,
    'can_write', public.has_platform_scope('ops.incident.write'),
    'incidents_open', coalesce((
      select jsonb_agg(jsonb_build_object(
        'id', i.id, 'title', i.title, 'severity', i.severity,
        'status', i.status, 'opened_at', i.opened_at,
        'affected_business_count', i.affected_business_count,
        'summary', i.summary
      ) order by case i.severity when 'critical' then 0 else 1 end, i.opened_at desc)
      from public.platform_incidents i
      where i.status in ('open','investigating')
    ), '[]'::jsonb),
    'incidents_resolved_7d', (
      select count(*) from public.platform_incidents i
      where i.status = 'resolved' and i.closed_at > now() - interval '7 days'
    ),
    'integrations', coalesce((
      select jsonb_agg(jsonb_build_object(
        'integration', s.integration, 'display_name', s.display_name,
        'status', s.status, 'last_check_at', s.last_check_at,
        'consecutive_failures', s.consecutive_failures,
        'latency_ms', s.latency_ms
      ) order by s.integration)
      from public.platform_integration_status s
    ), '[]'::jsonb),
    'background_failures_24h', (
      select count(*) from public.automation_runs r
      where r.status = 'failed' and r.executed_at > now() - interval '24 hours'
    ),
    'errors_24h', (
      select count(*) from public.platform_error_events e
      where e.captured_at > now() - interval '24 hours'
        and e.resolved_at is null
    )
  );
end $$;

comment on function public.platform_operations_overview() is
  'Operations panel. Requires ops.read; can_write reflects ops.incident.write. Returns no payload without the scope.';

create or replace function public.platform_security_overview()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not public.has_platform_scope('security.read') then
    return jsonb_build_object('authorized', false);
  end if;

  return jsonb_build_object(
    'authorized', true,
    'failed_signins_7d', (
      select count(*) from public.security_audit_log l
      where l.success = false and l.created_at > now() - interval '7 days'
    ),
    'events_by_type_7d', coalesce((
      select jsonb_agg(jsonb_build_object('event_type', x.event_type, 'total', x.n)
                       order by x.n desc)
      from (
        select l.event_type, count(*) as n
        from public.security_audit_log l
        where l.created_at > now() - interval '7 days'
        group by l.event_type
        order by count(*) desc
        limit 12
      ) x
    ), '[]'::jsonb),
    -- Refusals recorded by the authority layer itself: the access-review signal.
    'denied_platform_actions_7d', coalesce((
      select jsonb_agg(jsonb_build_object(
        'action', a.action, 'scope', a.actor_scope, 'total', a.n) order by a.n desc)
      from (
        select action, actor_scope, count(*) as n
        from public.platform_admin_audit
        where outcome = 'denied' and occurred_at > now() - interval '7 days'
        group by action, actor_scope
        order by count(*) desc
        limit 12
      ) a
    ), '[]'::jsonb),
    'grants_expiring_30d', coalesce((
      select jsonb_agg(jsonb_build_object(
        'employee_email', e.work_email, 'scope_key', g.scope_key, 'expires_at', g.expires_at)
        order by g.expires_at)
      from public.platform_permission_grants g
      join public.platform_employees e on e.id = g.employee_id
      where g.revoked_at is null and g.expires_at is not null
        and g.expires_at > now() and g.expires_at < now() + interval '30 days'
    ), '[]'::jsonb),
    'employees_suspended', (
      select count(*) from public.platform_employees e where e.employment_status = 'suspended'
    ),
    'grants_without_expiry', (
      select count(*) from public.platform_permission_grants g
      where g.revoked_at is null and g.expires_at is null
    ),
    'recent_events', coalesce((
      select jsonb_agg(jsonb_build_object(
        'created_at', l.created_at, 'event_type', l.event_type,
        'email', l.email, 'success', l.success, 'ip_address', l.ip_address)
        order by l.created_at desc)
      from (
        select * from public.security_audit_log order by created_at desc limit 25
      ) l
    ), '[]'::jsonb)
  );
end $$;

comment on function public.platform_security_overview() is
  'Security panel: sign-in failures, refusal signals, expiring and non-expiring grants. Requires security.read.';

create or replace function public.platform_analytics_overview()
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
begin
  if not public.has_platform_scope('analytics.read') then
    return jsonb_build_object('authorized', false);
  end if;

  return jsonb_build_object(
    'authorized', true,
    'businesses_total', (select count(*) from public.businesses),
    'businesses_new_30d', (
      select count(*) from public.businesses b where b.created_at > now() - interval '30 days'
    ),
    'staff_active', (select count(*) from public.staff s where s.active is not false),
    'accounts_total', (select count(*) from auth.users u),
    'accounts_new_30d', (
      select count(*) from auth.users u where u.created_at > now() - interval '30 days'
    ),
    -- Adoption is counted from real interaction events, not from entitlements.
    'module_adoption_30d', coalesce((
      select jsonb_agg(jsonb_build_object(
        'module_key', u.module_key, 'events', u.n, 'businesses', u.biz) order by u.n desc)
      from (
        select module_key, count(*) as n, count(distinct business_id) as biz
        from public.usage_events
        where occurred_at > now() - interval '30 days'
        group by module_key
        order by count(*) desc
        limit 10
      ) u
    ), '[]'::jsonb),
    'plan_mix', coalesce((
      select jsonb_agg(jsonb_build_object('plan', p.plan, 'total', p.n) order by p.n desc)
      from (
        select plan, count(*) as n from public.business_entitlements
        group by plan order by count(*) desc
      ) p
    ), '[]'::jsonb)
  );
end $$;

comment on function public.platform_analytics_overview() is
  'Adoption and platform performance panel. Requires analytics.read. Counts real events; never estimates.';

create or replace function public.platform_support_overview(p_search text default null)
returns jsonb
language plpgsql
stable
security definer
set search_path = public
as $$
declare
  v_q text := nullif(btrim(coalesce(p_search, '')), '');
begin
  if not public.has_platform_scope('support.accounts.read') then
    return jsonb_build_object('authorized', false);
  end if;

  return jsonb_build_object(
    'authorized', true,
    'can_write', public.has_platform_scope('support.accounts.write'),
    'accounts', coalesce((
      select jsonb_agg(jsonb_build_object(
        'user_id', a.id, 'email', a.email, 'created_at', a.created_at,
        -- auth.users differs between a bare Postgres shim (CI) and Supabase.
        -- Reading these two through jsonb keeps the panel honest on both
        -- instead of failing the whole query on a column that may not exist.
        'last_sign_in_at', to_jsonb(a) ->> 'last_sign_in_at',
        'account_type', t.account_type,
        'email_confirmed', (to_jsonb(a) ->> 'email_confirmed_at') is not null,
        'business_name', b.name,
        'business_id', b.id
      ) order by a.created_at desc)
      from (
        select * from auth.users u
        where v_q is null or u.email ilike '%' || v_q || '%'
        order by u.created_at desc
        limit 100
      ) a
      left join public.riverways_account_types t on t.user_id = a.id
      left join public.staff s on s.user_id = a.id
      left join public.businesses b on b.id = s.business_id
    ), '[]'::jsonb),
    'unconfirmed_30d', (
      select count(*) from auth.users u
      where (to_jsonb(u) ->> 'email_confirmed_at') is null
        and u.created_at > now() - interval '30 days'
    ),
    'accounts_without_business', (
      select count(*) from auth.users u
      where not exists (select 1 from public.staff s where s.user_id = u.id)
    )
  );
end $$;

comment on function public.platform_support_overview(text) is
  'Support panel: account context and classification. Requires support.accounts.read; can_write reflects support.accounts.write.';

-- ===========================================================================
-- 7. Grants
--    998 blanket-grants EXECUTE to authenticated after every dated migration,
--    so the authoritative REVOKEs for the internal helpers live in the Stage 2
--    closure file. Authorization here does not depend on that file: every
--    function above checks its own authority inside its body.
-- ===========================================================================
revoke all on function public.platform_employee_is_active(uuid) from public, anon, authenticated;
revoke all on function public.platform_heads_department(uuid) from public, anon, authenticated;
revoke all on function public.platform_supervises_department(uuid) from public, anon, authenticated;

revoke all on function public.platform_workforce_directory() from public, anon;
revoke all on function public.platform_employee_detail(uuid) from public, anon;
revoke all on function public.platform_set_employee_profile(uuid, text, text, uuid) from public, anon;
revoke all on function public.platform_department_upsert(text, text, text, uuid, boolean) from public, anon;
revoke all on function public.platform_reactivate_employee(uuid, text) from public, anon;
revoke all on function public.platform_assignment_create(text, text, uuid, text, text, timestamptz, text, text, text, boolean, text, text) from public, anon;
revoke all on function public.platform_assignment_reassign(uuid, uuid, text) from public, anon;
revoke all on function public.platform_assignment_update(uuid, text, text, text) from public, anon;
revoke all on function public.platform_my_workspace() from public, anon;
revoke all on function public.platform_department_work(text) from public, anon;
revoke all on function public.platform_operations_overview() from public, anon;
revoke all on function public.platform_security_overview() from public, anon;
revoke all on function public.platform_analytics_overview() from public, anon;
revoke all on function public.platform_support_overview(text) from public, anon;

grant execute on function public.platform_workforce_directory() to authenticated;
grant execute on function public.platform_employee_detail(uuid) to authenticated;
grant execute on function public.platform_set_employee_profile(uuid, text, text, uuid) to authenticated;
grant execute on function public.platform_department_upsert(text, text, text, uuid, boolean) to authenticated;
grant execute on function public.platform_reactivate_employee(uuid, text) to authenticated;
grant execute on function public.platform_assignment_create(text, text, uuid, text, text, timestamptz, text, text, text, boolean, text, text) to authenticated;
grant execute on function public.platform_assignment_reassign(uuid, uuid, text) to authenticated;
grant execute on function public.platform_assignment_update(uuid, text, text, text) to authenticated;
grant execute on function public.platform_my_workspace() to authenticated;
grant execute on function public.platform_department_work(text) to authenticated;
grant execute on function public.platform_operations_overview() to authenticated;
grant execute on function public.platform_security_overview() to authenticated;
grant execute on function public.platform_analytics_overview() to authenticated;
grant execute on function public.platform_support_overview(text) to authenticated;
