-- Convergence prerequisites: the objects production never received.
--
-- SEQUENCE KEY: the file was authored 2026-10-24 but is numbered
-- 20260914180000 deliberately. This chain encodes dependency order in the
-- filename (see plan_migration_convergence.py: "filename order IS dependency
-- order"), and this file must run before 20261024000000_harden_mass_assignment_
-- column_privileges.sql, whose line 150 does an unguarded
-- GRANT INSERT (name, code, ...) ON TABLE public.teams. Numbering it to sort
-- first keeps the reviewed set strictly filename-sorted, so the required
-- convergencePlan contract test stays unchanged instead of being relaxed.
--
-- WHY THIS EXISTS
-- Six migrations in the reviewed apply set abort on a production-equivalent
-- database because they reference objects production never received. Each
-- reference is unguarded (a bare REVOKE, GRANT or DML), so the whole migration
-- aborts rather than degrading:
--
--   20260914190000_harden_mass_assignment_column_privileges.sql:150
--     column "code" of relation "teams" does not exist
--   zzzzzzzzzzzzzzzzzzzzz_org_unit_lifecycle_closure.sql:83
--     column "code" of relation "teams" does not exist
--   zzzc_my_security_events.sql:56
--     relation "public.security_audit_log" does not exist
--   zzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_function_privilege_closure.sql:92
--     function enforce_subscription_checkout_rate_limit() does not exist
--   zzzzzzzzzzzzzzzzzzzzzzzzzzzzzzz_privileged_function_exposure_closure.sql:403
--     function "cost_governor_resolve_plan(uuid)" does not exist
--
-- The sixth, 20261022090000_account_deletion_scheduler_auth_repair.sql failing on
-- vault.secrets, is NOT a defect: vault.secrets exists in production and is only
-- absent from the schema-only restore. Same category as the earlier
-- storage.buckets.lifecycle_configuration false positive. No action here.
--
-- ROOT CAUSE
-- `teams` and `announcements` predate 039_operations_backbone.sql /
-- 20260818130000_reconcile_duplicate_tables.sql, so those files'
-- `CREATE TABLE IF NOT EXISTS` silently skipped and the columns they declare were
-- never added. The security-infrastructure pair and the two functions were only
-- ever defined by later-sorting files that production never replayed.
--
-- SCOPE
-- Additive and idempotent. No column is dropped, no data is touched, no existing
-- object is replaced except the two functions, which are created exactly as their
-- defining migrations declare them. Verified against a production restore
-- (545 tables) and against live production read-only.

-- ---------------------------------------------------------------------------
-- 1. teams: the four columns 039_operations_backbone.sql declares
-- ---------------------------------------------------------------------------
ALTER TABLE public.teams ADD COLUMN IF NOT EXISTS code TEXT;
ALTER TABLE public.teams ADD COLUMN IF NOT EXISTS lead_id UUID REFERENCES public.staff(id) ON DELETE SET NULL;
ALTER TABLE public.teams ADD COLUMN IF NOT EXISTS description TEXT;
ALTER TABLE public.teams ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ DEFAULT NOW();

-- ---------------------------------------------------------------------------
-- 2. announcements: the columns the org-unit closure grants INSERT/UPDATE on.
--    The live table carries only 8 columns; the closure names 14.
-- ---------------------------------------------------------------------------
ALTER TABLE public.announcements ADD COLUMN IF NOT EXISTS target_audience TEXT;
ALTER TABLE public.announcements ADD COLUMN IF NOT EXISTS target_department_id UUID REFERENCES public.departments(id) ON DELETE SET NULL;
ALTER TABLE public.announcements ADD COLUMN IF NOT EXISTS target_staff_ids UUID[];
ALTER TABLE public.announcements ADD COLUMN IF NOT EXISTS attachments JSONB DEFAULT '[]';
ALTER TABLE public.announcements ADD COLUMN IF NOT EXISTS is_dismissible BOOLEAN DEFAULT TRUE;
ALTER TABLE public.announcements ADD COLUMN IF NOT EXISTS expires_at TIMESTAMPTZ;
ALTER TABLE public.announcements ADD COLUMN IF NOT EXISTS start_date TIMESTAMPTZ;
ALTER TABLE public.announcements ADD COLUMN IF NOT EXISTS end_date TIMESTAMPTZ;

-- ---------------------------------------------------------------------------
-- 3. security_audit_log: column shape matches
--    20260901000000_security_canonical_tables.sql and zzz_auth_protocol_repair.sql
--    exactly. Keep in sync.
-- ---------------------------------------------------------------------------
CREATE TABLE IF NOT EXISTS public.security_audit_log (
  id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
  event_type TEXT NOT NULL,
  user_id UUID,
  email TEXT,
  ip_address TEXT,
  user_agent TEXT,
  business_id UUID,
  metadata JSONB DEFAULT '{}',
  success BOOLEAN DEFAULT TRUE,
  created_at TIMESTAMPTZ DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_security_audit_created ON public.security_audit_log(created_at DESC);

ALTER TABLE public.security_audit_log ENABLE ROW LEVEL SECURITY;

-- ---------------------------------------------------------------------------
-- 4. enforce_subscription_checkout_rate_limit(): verbatim from
--    20260914195000_harden_payment_checkout_rate_limit.sql.
--
--    NOTE FOR REVIEW: the trigger below is part of that migration's intent and
--    bounds checkout attempts on the payment ledger. It is a behavioural change
--    on the money path and must be reviewed before any production apply. It is
--    included so the candidate converges to the declared intent rather than
--    leaving the guard defined but unenforced.
-- ---------------------------------------------------------------------------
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

drop trigger if exists trg_payment_checkout_rate_limit on public.payment_transactions;
create trigger trg_payment_checkout_rate_limit
before insert on public.payment_transactions
for each row execute function public.enforce_subscription_checkout_rate_limit();

-- ---------------------------------------------------------------------------
-- 5. cost_governor_resolve_plan(uuid): verbatim from 20260824170000_cost_governor.sql
-- ---------------------------------------------------------------------------
create or replace function public.cost_governor_resolve_plan(p_business_id uuid)
returns text
language plpgsql
security definer
set search_path = public
as $$
declare
  v_plan text;
begin
  if to_regclass('public.business_entitlements') is not null then
    select plan into v_plan from public.business_entitlements where business_id = p_business_id;
  end if;
  if v_plan is null and to_regclass('public.business_subscriptions') is not null then
    select bs.plan_code into v_plan from public.business_subscriptions bs
    where bs.business_id = p_business_id order by bs.created_at desc limit 1;
  end if;
  return coalesce(lower(v_plan), 'free');
end $$;

revoke execute on function public.cost_governor_resolve_plan(uuid) from public, anon;
grant execute on function public.cost_governor_resolve_plan(uuid) to service_role;

-- ---------------------------------------------------------------------------
-- verify
-- ---------------------------------------------------------------------------
DO $verify$
DECLARE v_n integer; v_missing text;
BEGIN
  SELECT string_agg(c, ', ') INTO v_missing
    FROM (VALUES ('code'),('lead_id'),('description'),('updated_at')) v(c)
   WHERE NOT EXISTS (SELECT 1 FROM information_schema.columns
                      WHERE table_schema='public' AND table_name='teams' AND column_name=v.c);
  IF v_missing IS NOT NULL THEN
    RAISE EXCEPTION 'teams still missing columns: %', v_missing;
  END IF;

  SELECT string_agg(c, ', ') INTO v_missing
    FROM (VALUES ('target_audience'),('target_department_id'),('target_staff_ids'),('attachments'),
                 ('is_dismissible'),('expires_at'),('start_date'),('end_date')) v(c)
   WHERE NOT EXISTS (SELECT 1 FROM information_schema.columns
                      WHERE table_schema='public' AND table_name='announcements' AND column_name=v.c);
  IF v_missing IS NOT NULL THEN
    RAISE EXCEPTION 'announcements still missing columns: %', v_missing;
  END IF;

  IF to_regclass('public.security_audit_log') IS NULL THEN
    RAISE EXCEPTION 'public.security_audit_log was not created';
  END IF;

  IF to_regprocedure('public.enforce_subscription_checkout_rate_limit()') IS NULL THEN
    RAISE EXCEPTION 'enforce_subscription_checkout_rate_limit() was not created';
  END IF;

  IF to_regprocedure('public.cost_governor_resolve_plan(uuid)') IS NULL THEN
    RAISE EXCEPTION 'cost_governor_resolve_plan(uuid) was not created';
  END IF;
END
$verify$;
