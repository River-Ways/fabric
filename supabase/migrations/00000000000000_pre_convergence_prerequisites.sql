-- 00000000000000_pre_convergence_prerequisites.sql
--
-- Prerequisites the reviewed convergence apply-set assumes but never installs.
-- This file must run BEFORE the rest of the set: two of its statements remove
-- blockers that otherwise abort the set at position 2.
--
-- WHY THIS EXISTS
-- ---------------
-- The apply set was derived from a chain-built database. On the REAL production
-- shape it aborts in several places, and one of those defects silently converts
-- a working payment path into a broken one. Every defect below is reproduced on
-- a schema-only clone of production.
--
--   A. teams.code (and lead_id, description, updated_at) are absent on
--      production. `teams` predates 039_operations_backbone.sql, whose
--      `CREATE TABLE IF NOT EXISTS teams` was therefore a no-op and whose later
--      columns never landed. 20260914190000_harden_mass_assignment_column_
--      privileges.sql line 150 does `GRANT INSERT (name, code, ...) ON teams`,
--      which raises 42703 and aborts the set at position 2. The same gap aborts
--      zzzzzzzzzzzzzzzzzzzzz_org_unit_lifecycle_closure.sql at position 21.
--      A migration replay cannot fix this: the declaring statement is
--      `IF NOT EXISTS` and is a no-op again. Only an explicit additive ALTER can.
--      (Same root cause and same remedy as 20261016120000_convergence_residual_
--      column_repair.sql, which runs too late to unblock position 2.)
--
--   B. staff.functional_role_id and the announcements columns are absent for the
--      same reason, and abort zzzzzzzzzzzzzzzzzzzzz_staff_directory_field_privacy
--      (position 22) and the announcements GRANTs respectively.
--
--   C. enforce_subscription_checkout_rate_limit() is defined ONLY by
--      20260914195000_harden_payment_checkout_rate_limit.sql, which the set
--      omits. zzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_function_privilege_closure.sql
--      REVOKEs it unguarded (line 92), so the set aborts at position 28. The
--      definition is reproduced verbatim from that migration.
--
--   D. THE PAYMENT DEFECT (section D below). zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_
--      closure.sql (in the set, position 23) injects
--      `PERFORM public.assert_business_access(p_business_id);` into every
--      SECURITY DEFINER function that takes p_business_id, is executable by
--      `authenticated`, and does not already mention assert_business_access,
--      is_business_member or auth.uid(). Production's emit_business_event
--      matches that predicate, so the injection makes it require a JWT.
--
--      assert_business_access RAISES 42501 whenever auth.uid() IS NULL. The
--      only escape is is_business_member, which deliberately treats a JWT-less
--      server session (triggers, pg_cron, service_role) as authorized. That
--      function is defined ONLY by zz_rpc_role_authorization_closure.sql, which
--      the set omits. So on production the injected guard can never be satisfied
--      by the callers that actually run it.
--
--      Blast radius, measured on the clone: every table whose trigger emits a
--      business event becomes unwritable by a JWT-less session -- payments,
--      invoices, business_subscriptions, deals, leads, staff, projects, tasks,
--      products, payroll_runs, purchase_orders, quotes, sales_orders,
--      expense_claims, avenize_suppliers. `INSERT INTO payments` returns
--      "ERROR: Authentication required" (assert_business_access, line 6). That
--      is why production has never completed a successful subscription
--      transaction: settle_verified_paystack_payment inserts into payments.
--
--      is_business_member is reproduced verbatim from zz_rpc_role_authorization_
--      closure.sql. It is NOT a new or weakened boundary: it is the certified
--      definition the contract already records, and it preserves the JWT-less
--      bypass the chain has always relied on while still requiring membership
--      for any browser session.
--
--      Installing only is_business_member is NOT sufficient. The guard is written
--      into emit_business_event by the set's own migration, so the function's text
--      must already satisfy the injector's exclusion predicate before the injector
--      runs. Section D therefore also redefines emit_business_event with the
--      certified membership check in its body, which is what stops the injection.

-- DELIBERATELY NOT INCLUDED
-- -------------------------
-- get_events_in_range is NOT touched. Production carries a 3-arg overload
-- returning the richer shape that src/pages/Calendar.tsx reads (start_time,
-- location, status, organizer_name). The only migration that redefines it
-- (zz_rpc_tenant_guards_closure.sql) is not in the set, so the set never
-- conflicts with it and the live contract stays intact.
--
-- Every statement is idempotent and forward-only: CREATE OR REPLACE, ADD COLUMN
-- IF NOT EXISTS, guarded on to_regclass so a genuinely absent table cannot abort
-- the file. No column is emitted NOT NULL inline, because adding a NOT NULL
-- column to a table with existing rows fails; the one NOT NULL column here
-- (announcements.view_count) is given a non-null default, which backfills.

\set ON_ERROR_STOP on

-- The helper definitions below reference functions (get_current_accessible_
-- businesses, process_business_event) that this file may run before on a
-- from-scratch replay, where it sorts first. Deferring body validation keeps the
-- file order-independent: on a hand-managed database those functions already
-- exist, and on a fresh replay the chain defines them later in the same run.
set check_function_bodies = off;

-- ===========================================================================
-- A. Column prerequisites (root cause: CREATE TABLE IF NOT EXISTS no-op)
-- ===========================================================================

do $$
begin
  if to_regclass('public.teams') is not null then
    alter table public.teams add column if not exists code text;
    alter table public.teams add column if not exists lead_id uuid;
    alter table public.teams add column if not exists description text;
    alter table public.teams add column if not exists updated_at timestamptz default now();
  end if;
end $$;

do $$
begin
  if to_regclass('public.staff') is not null then
    alter table public.staff add column if not exists functional_role_id uuid;
  end if;
end $$;

do $$
begin
  if to_regclass('public.announcements') is not null then
    alter table public.announcements add column if not exists target_audience text default 'all';
    alter table public.announcements add column if not exists target_department_id uuid;
    alter table public.announcements add column if not exists target_staff_ids uuid[];
    alter table public.announcements add column if not exists attachments jsonb;
    alter table public.announcements add column if not exists expires_at timestamp;
    alter table public.announcements add column if not exists start_date date;
    alter table public.announcements add column if not exists end_date date;
    alter table public.announcements add column if not exists author_id uuid;
    alter table public.announcements add column if not exists status text default 'active';
    alter table public.announcements add column if not exists updated_at timestamptz default now();
    alter table public.announcements add column if not exists view_count integer not null default 0;
  end if;
end $$;

-- ===========================================================================
-- B. is_business_member -- the JWT-less server-session bypass
-- ===========================================================================
-- Verbatim from zz_rpc_role_authorization_closure.sql. Without this, the guard
-- the set injects into emit_business_event cannot be satisfied by the triggers,
-- cron jobs and service_role callers that invoke it.

create or replace function public.is_business_member(p_business_id uuid)
returns boolean language sql stable as $$
  -- Server-side sessions (no JWT claims: triggers, migrations, cron, service
  -- role) are authorized by design; otherwise membership is required.
  select (coalesce(nullif(current_setting('request.jwt.claims', true), ''), '{}')::jsonb->>'sub') is null
      or exists (
           select 1 from public.get_current_accessible_businesses() ab
           where ab.business_id = p_business_id
         );
$$;

-- ===========================================================================
-- C. enforce_subscription_checkout_rate_limit
-- ===========================================================================
-- Verbatim from 20260914195000_harden_payment_checkout_rate_limit.sql, which the
-- set omits while still revoking this function.

create or replace function public.enforce_subscription_checkout_rate_limit()
returns trigger
language plpgsql
security definer
set search_path = public, pg_temp
as $$
declare
  v_window_seconds integer := 60;
  v_max_attempts integer := 10;
  v_recent integer;
begin
  -- Only checkout creation is rate limited; settlement and refund writes are
  -- provider-driven and must never be blocked by this guard.
  if new.kind is distinct from 'subscription_checkout' then
    return new;
  end if;

  perform pg_advisory_xact_lock(
    hashtextextended('subscription_checkout:' || new.business_id::text, 0)
  );

  select count(*)
    into v_recent
  from public.payment_transactions pt
  where pt.business_id = new.business_id
    and pt.kind = 'subscription_checkout'
    and pt.created_at > now() - make_interval(secs => v_window_seconds);

  if v_recent >= v_max_attempts then
    raise exception 'Too many checkout attempts. Please wait a moment and try again.'
      using errcode = '54000';
  end if;

  return new;
end;
$$;

revoke all on function public.enforce_subscription_checkout_rate_limit() from public, anon, authenticated;

do $$
begin
  if to_regclass('public.payment_transactions') is not null then
    drop trigger if exists trg_payment_checkout_rate_limit on public.payment_transactions;
    create trigger trg_payment_checkout_rate_limit
    before insert on public.payment_transactions
    for each row execute function public.enforce_subscription_checkout_rate_limit();
  end if;
end $$;

comment on function public.enforce_subscription_checkout_rate_limit() is
  'Security boundary: serialized per-business rate limit on subscription checkout ledger inserts.';

-- ===========================================================================
-- D. emit_business_event -- the event bus must stay callable without a JWT
-- ===========================================================================
-- The tenant guard injector (zzzzzzzzzzzzzzzzzzzzzz_tenant_rpc_authorization_
-- closure.sql, in the apply set) skips a function whose body already mentions
-- `is_business_member`. Production's emit_business_event does not, so the
-- injector would rewrite it to call assert_business_access, which raises for any
-- JWT-less caller -- and 34 triggers on the money and operations tables funnel
-- through this function.
--
-- This is the certified definition from zz_rpc_role_authorization_closure.sql:
-- production's body with a membership check in place of the unusable auth check.
-- Because the body now names is_business_member, the injector leaves it alone.
-- is_business_member above is defined first so this body resolves.

create or replace function public.emit_business_event(
  p_business_id uuid,
  p_event_type text,
  p_entity_type text,
  p_entity_id uuid default null::uuid,
  p_payload jsonb default '{}'::jsonb,
  p_related_entities jsonb default '[]'::jsonb,
  p_source text default 'system'::text,
  p_actor_id uuid default null::uuid,
  p_capture_mode text default null::text,
  p_confidence numeric default null::numeric
)
returns uuid
language plpgsql
security definer
as $function$
declare
  v_id uuid;
  v_hash text;
begin
  -- Membership authorization. Server-side sessions (triggers, cron, service
  -- role) carry no JWT subject and are authorized by design; a browser session
  -- must be a member of the business it is emitting for.
  if not public.is_business_member(p_business_id) then
    raise exception 'Unauthorized: not a member of this business';
  end if;

  v_hash := md5(
    coalesce(p_business_id::text,'') || '|' || p_event_type || '|' ||
    coalesce(p_entity_id::text,'') || '|' || p_payload::text
  );

  -- Idempotency: if the exact same event was already raised, return it.
  select id into v_id from business_events
  where business_id = p_business_id
    and event_type = p_event_type
    and coalesce(entity_id::text,'') = coalesce(p_entity_id::text,'')
    and md5(coalesce(business_id::text,'') || '|' || event_type || '|' ||
            coalesce(entity_id::text,'') || '|' || payload::text) = v_hash
  order by occurred_at desc limit 1;

  if v_id is not null then
    return v_id;
  end if;

  insert into business_events (
    business_id, event_type, entity_type, entity_id, payload,
    related_entities, source, actor_id, capture_mode, confidence
  ) values (
    p_business_id, p_event_type, p_entity_type, p_entity_id, p_payload,
    p_related_entities, p_source, p_actor_id, p_capture_mode, p_confidence
  ) returning id into v_id;

  -- Fire downstream handlers. Each handler is a separate function so a
  -- failure in one does not block the others or the event commit.
  perform process_business_event(v_id);

  return v_id;
end;
$function$;

-- ===========================================================================
-- E. Assert the payment path the set is about to guard is satisfiable
-- ===========================================================================
-- Fail closed and loudly if the bypass is missing, rather than converging into a
-- database that cannot record a payment.

do $$
begin
  if to_regprocedure('public.is_business_member(uuid)') is null then
    raise exception 'prerequisite failed: public.is_business_member(uuid) is missing; the tenant guard injected by the apply set cannot be satisfied by JWT-less server sessions';
  end if;
  if to_regprocedure('public.enforce_subscription_checkout_rate_limit()') is null then
    raise exception 'prerequisite failed: public.enforce_subscription_checkout_rate_limit() is missing';
  end if;
  if to_regclass('public.teams') is not null
     and not exists (
       select 1 from information_schema.columns
       where table_schema = 'public' and table_name = 'teams' and column_name = 'code'
     ) then
    raise exception 'prerequisite failed: public.teams.code is missing';
  end if;
end $$;
