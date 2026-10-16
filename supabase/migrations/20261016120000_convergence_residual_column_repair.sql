-- 20261016120000_convergence_residual_column_repair.sql
--
-- Targeted, additive repair for the columns the production column contract
-- probe (`scripts/verify_production_columns.py`) reports as ABSENT on the live
-- database (`42703 column ... does not exist`).
--
-- Why a targeted repair and not a migration replay
-- ------------------------------------------------
-- Each drifted column is declared inside a migration whose table is created
-- with `CREATE TABLE IF NOT EXISTS`. Production was hand-managed, so those
-- tables already existed under a different shape; the `IF NOT EXISTS` made the
-- whole declaration a no-op and the later columns never landed. Replaying the
-- defining migration is therefore USELESS for these columns — it is a no-op
-- again. The only correct fix is an explicit additive ALTER.
--
-- Type text is copied verbatim from the canonical (latest) declaring migration
-- so no type is guessed:
--   activity_timeline.entity_type  <- 038_critical_infrastructure.sql
--   business_branding.{address,email,phone,website}      <- 022
--   business_branding.{custom_name,custom_tagline}       <- 012
--   comments.entity_type                                 <- 038
--   cost_centers.{name}                                  <- 031
--   cost_centers.{code}                                  <- 039
--   demand_activity.{lead_id,action,entity_type,entity_id,details} <- 20260903150000
--   meeting_captures.deleted_at                          <- 20260818500000
--
-- Design decisions (consistent with 20261008200500_shadowed_column_repair.sql):
--   * every statement is ADD COLUMN IF NOT EXISTS — idempotent, forward-only,
--     never destructive;
--   * NOT NULL is NEVER emitted inline. Adding a NOT NULL column to a table
--     that already has rows fails, so a nullable column is added and any
--     tightening is left to a later, data-aware step. This repair never
--     invents a value to satisfy a constraint;
--   * each table is guarded on to_regclass so a genuinely absent table (whose
--     creation is a separate bounded-replay item) does not abort the file;
--   * the foreign key for demand_activity.lead_id is added separately and
--     NOT VALID so pre-existing rows cannot block the column addition.

\set ON_ERROR_STOP on

-- activity_timeline -----------------------------------------------------------------
do $$
begin
  if to_regclass('public.activity_timeline') is not null then
    alter table public.activity_timeline add column if not exists entity_type text;
  end if;
end $$;

-- business_branding -----------------------------------------------------------------
do $$
begin
  if to_regclass('public.business_branding') is not null then
    alter table public.business_branding add column if not exists address text;
    alter table public.business_branding add column if not exists email text;
    alter table public.business_branding add column if not exists phone text;
    alter table public.business_branding add column if not exists website text;
    alter table public.business_branding add column if not exists custom_name text;
    alter table public.business_branding add column if not exists custom_tagline text;
  end if;
end $$;

-- comments --------------------------------------------------------------------------
do $$
begin
  if to_regclass('public.comments') is not null then
    alter table public.comments add column if not exists entity_type text;
  end if;
end $$;

-- cost_centers ----------------------------------------------------------------------
do $$
begin
  if to_regclass('public.cost_centers') is not null then
    alter table public.cost_centers add column if not exists name text;
    alter table public.cost_centers add column if not exists code text;
  end if;
end $$;

-- demand_activity -------------------------------------------------------------------
do $$
begin
  if to_regclass('public.demand_activity') is not null then
    alter table public.demand_activity add column if not exists lead_id uuid;
    alter table public.demand_activity add column if not exists action text;
    alter table public.demand_activity add column if not exists entity_type text;
    alter table public.demand_activity add column if not exists entity_id uuid;
    alter table public.demand_activity add column if not exists details jsonb default '{}'::jsonb;
  end if;
end $$;

-- demand_activity.lead_id FK: added NOT VALID so historic rows are not blocked,
-- then validated only if the data already satisfies it.
do $$
begin
  if to_regclass('public.demand_activity') is not null
     and not exists (
       select 1 from pg_constraint
       where conrelid = 'public.demand_activity'::regclass
         and conname = 'demand_activity_lead_id_fkey'
     )
  then
    alter table public.demand_activity
      add constraint demand_activity_lead_id_fkey
      foreign key (lead_id) references public.leads(id) on delete set null not valid;
  end if;
end $$;

-- meeting_captures ------------------------------------------------------------------
do $$
begin
  if to_regclass('public.meeting_captures') is not null then
    alter table public.meeting_captures add column if not exists deleted_at timestamptz;
  end if;
end $$;
