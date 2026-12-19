-- =============================================================================
-- ENTITLEMENT ENFORCEMENT — restore fail-closed module access
-- =============================================================================
-- DEFECT (verified against the live database on 2026-12-19, not inferred):
--
--   public.can_access_module(uuid,text) had drifted from the canonical two-flag
--   definition and FAILED OPEN:
--
--       v_entitled := COALESCE((v_features ->> p_module_key)::boolean, true);
--       RETURN jsonb_build_object('can_access', v_entitled,
--                                 'entitled',   v_entitled,
--                                 'ready',      true);
--
--   Reproduced as a real free-plan owner:
--     * unknown / nonexistent module  -> can_access = true   (must deny)
--     * every module on a free plan   -> can_access = true   (must be gated)
--     * `ready` hardcoded true        -> module_status ignored entirely
--
--   public.list_accessible_modules(uuid) carried the same defect (COALESCE ...,
--   true; ready := true) and returned a hardcoded key list, so the two-flag gate
--   was not enforced anywhere.
--
--   The live database also lacked the module catalogue: module_plan_tiers held a
--   single row ('discovery'), so there was nothing to gate against. No migration
--   in this repository defines the JSONB implementation — the live functions
--   were changed out of band.
--
-- FIX:
--   1. Re-seed the canonical module catalogue on the LIVE plan scale (0-5).
--   2. Re-create both gate functions so they fail closed, honour
--      module_status.ready, honour the seven-day trial, and derive entitlement
--      from ONE resolver.
--   3. Re-assert that entitlement writes are server-only (RLS defence in depth).
--
-- PLAN SCALE
--   The live commercial catalogue (pricing_tiers + useEntitlement.PLANS) is
--   0 free · 1 starter · 2 team · 3 business · 4 pro · 5 scale.
--   The original catalogue was written on a 0-3 scale
--   (0 free · 1 starter · 2 professional · 3 enterprise). This file keeps the
--   live 0-5 scale and translates the original intent:
--       starter(1)      -> starter(1)
--       professional(2) -> team(2)
--       enterprise(3)   -> pro(4)
--   Where a module also exists as a feature flag, the minimum tier is the
--   lowest plan whose get_plan_features() grants that flag, so the module gate
--   and the feature gate cannot disagree about what a plan bought.
--
-- FOUNDATION (tier 0) — keeps a post-trial workspace usable instead of empty:
--   crm, projects            granted to `free` by get_plan_features('free')
--   tasks, approvals,
--   calendar, hr             core workspace every plan gets (BASE_TOOLS)
--
-- READINESS
--   Values are preserved from the canonical seed (20260101000005) and are NOT
--   relaxed here: readiness gates every plan, including paid ones. Flipping a
--   module to ready is a deliberate launch decision, not part of an
--   authorization fix.
-- =============================================================================

-- -----------------------------------------------------------------------------
-- 1. Plan tier resolver — live 0-5 scale + the legacy aliases the plan CHECK
--    still permits. An unknown plan code resolves to 0 (free), never higher.
-- -----------------------------------------------------------------------------
create or replace function public.resolve_plan_tier(p_business_id uuid)
returns integer
language plpgsql
stable
set search_path = public, pg_temp
as $$
declare
  v_plan text;
begin
  select e.plan into v_plan
  from public.business_entitlements e
  where e.business_id = p_business_id;

  return case lower(coalesce(v_plan, 'free'))
    when 'free'         then 0
    when 'starter'      then 1
    when 'team'         then 2
    when 'growth'       then 2   -- legacy alias (professional-era code)
    when 'professional' then 2   -- legacy alias
    when 'business'     then 3
    when 'pro'          then 4
    when 'scale'        then 5
    when 'enterprise'   then 5   -- legacy alias
    else 0
  end;
end;
$$;

-- -----------------------------------------------------------------------------
-- 2. Module catalogue. Idempotent: re-running converges, never duplicates.
-- -----------------------------------------------------------------------------
insert into public.module_plan_tiers (module_key, min_plan_tier, display_name, category) values
  ('crm',           0, 'CRM',                'sell'),
  ('projects',      0, 'Projects',           'ops'),
  ('tasks',         0, 'Tasks',              'mywork'),
  ('approvals',     0, 'Approvals',          'mywork'),
  ('calendar',      0, 'Calendar',           'mywork'),
  ('hr',            0, 'People',             'people'),
  ('finance',       1, 'Finance',            'money'),
  ('chat',          1, 'Chat',               'communicate'),
  ('inventory',     1, 'Inventory',          'ops'),
  ('knowledge',     2, 'Docs',               'mywork'),
  ('legal',         2, 'Legal',              'ops'),
  ('procurement',   2, 'Procurement',        'ops'),
  ('intelligence',  2, 'Insights',           'home'),
  ('market',        2, 'Market Index',       'home'),
  ('memory',        2, 'Org Memory',         'mywork'),
  ('reality_gap',   2, 'Reality Gap',        'controls'),
  ('self_audit',    2, 'Self-Audit',         'controls'),
  ('cockpit',       2, 'Executive Cockpit',  'home'),
  ('wall',          2, 'Company Wall',       'communicate'),
  ('discovery',     2, 'Discovery',          'reach'),
  ('reports',       4, 'Reports',            'analytics'),
  ('automations',   4, 'Automations',        'ops'),
  ('sso',           4, 'SSO',                'settings'),
  ('api',           4, 'API & Webhooks',     'settings'),
  ('multi_company', 4, 'Multi-Company',      'settings'),
  ('security',      4, 'Security',           'settings')
on conflict (module_key) do update set
  min_plan_tier = excluded.min_plan_tier,
  display_name  = excluded.display_name,
  category      = excluded.category;

-- Readiness — canonical values. `discovery` was already live; re-asserting it
-- keeps this file idempotent against a database seeded by either path.
insert into public.module_status (module_key, ready, notes) values
  ('crm',           true,  'deals + contacts persist'),
  ('projects',      true,  'projects persist'),
  ('tasks',         true,  'tasks persist'),
  ('approvals',     true,  'approvals + actions persist'),
  ('calendar',      true,  'events persist'),
  ('hr',            true,  'staff + contracts persist'),
  ('finance',       true,  'transactions + invoices persist'),
  ('chat',          true,  'messages persist'),
  ('inventory',     true,  'stock persists'),
  ('knowledge',     true,  'kb_pages persist'),
  ('legal',         true,  'legal_contracts/cases/obligations persist'),
  ('procurement',   true,  'purchase_requests + rfqs persist'),
  ('intelligence',  true,  'calls real RPCs'),
  ('market',        true,  'calls market_intelligence RPC'),
  ('memory',        true,  'organizational_memory persists'),
  ('reality_gap',   true,  'reality_gaps persists'),
  ('self_audit',    true,  'calls run_system_health_audit'),
  ('cockpit',       true,  'reads real transactions/deals/staff + RPCs'),
  ('wall',          true,  'recognition + announcements + events + polls persist'),
  ('discovery',     true,  'discovery intelligence persists'),
  ('reports',       false, 'uses demo/mock data — not yet reading real aggregates'),
  ('automations',   false, 'execution engine exists; readiness review outstanding'),
  ('sso',           false, 'SSO settings page exists; no IdP integration wired'),
  ('api',           false, 'key issuance/gating not certified end to end'),
  ('multi_company', false, 'subsidiaries exist; readiness review outstanding'),
  ('security',      false, 'security settings page exists; audit enforcement incomplete')
on conflict (module_key) do update set
  ready = excluded.ready,
  notes = excluded.notes;

-- -----------------------------------------------------------------------------
-- 3. The single module authority. Fail closed. Return type is the canonical
--    TABLE shape, so the live JSONB variant must be dropped first
--    (CREATE OR REPLACE cannot change a return type).
-- -----------------------------------------------------------------------------
drop function if exists public.can_access_module(uuid, text);

create function public.can_access_module(p_business_id uuid, p_module_key text)
returns table (
  can_access   boolean,
  entitled     boolean,
  ready        boolean,
  min_tier     integer,
  current_tier integer
)
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  v_min_tier integer;
  v_ready    boolean;
  v_current  integer;
  v_in_trial boolean;
begin
  -- Membership is the outer boundary: a non-member learns nothing at all.
  if not exists (
    select 1 from public.get_current_staff() cs
    where cs.business_id = p_business_id
  ) then
    raise exception 'Not authorized' using errcode = '42501';
  end if;

  select m.min_plan_tier into v_min_tier
  from public.module_plan_tiers m
  where m.module_key = p_module_key;

  -- Unknown module: deny. Never infer entitlement from an absent key.
  if v_min_tier is null then
    return query select false, false, false, null::integer, null::integer;
    return;
  end if;

  select coalesce(s.ready, false) into v_ready
  from public.module_status s
  where s.module_key = p_module_key;

  v_current  := public.resolve_plan_tier(p_business_id);
  v_in_trial := public.is_business_in_trial(p_business_id);

  return query select
    (v_in_trial or v_current >= v_min_tier) and v_ready,
    (v_in_trial or v_current >= v_min_tier),
    v_ready,
    v_min_tier,
    v_current;
end;
$$;

-- -----------------------------------------------------------------------------
-- 4. Batch helper for the sidebar. Returns every catalogue module with its
--    flags (the client intersects can_access AND entitled AND ready).
-- -----------------------------------------------------------------------------
drop function if exists public.list_accessible_modules(uuid);

create function public.list_accessible_modules(p_business_id uuid)
returns table (
  module_key text,
  can_access boolean,
  entitled   boolean,
  ready      boolean
)
language plpgsql
stable
security definer
set search_path = public, pg_temp
as $$
declare
  v_current  integer;
  v_in_trial boolean;
begin
  if not exists (
    select 1 from public.get_current_staff() cs
    where cs.business_id = p_business_id
  ) then
    raise exception 'Not authorized' using errcode = '42501';
  end if;

  v_current  := public.resolve_plan_tier(p_business_id);
  v_in_trial := public.is_business_in_trial(p_business_id);

  return query
  select
    t.module_key,
    (v_in_trial or v_current >= t.min_plan_tier) and coalesce(s.ready, false),
    (v_in_trial or v_current >= t.min_plan_tier),
    coalesce(s.ready, false)
  from public.module_plan_tiers t
  left join public.module_status s on s.module_key = t.module_key
  order by t.min_plan_tier, t.module_key;
end;
$$;

-- -----------------------------------------------------------------------------
-- 5. Privileges. Dropping a function drops its grants, so re-assert them.
--    No client role may execute these anonymously.
-- -----------------------------------------------------------------------------
revoke all on function public.can_access_module(uuid, text)   from public;
revoke all on function public.can_access_module(uuid, text)   from anon;
revoke all on function public.list_accessible_modules(uuid)   from public;
revoke all on function public.list_accessible_modules(uuid)   from anon;
revoke all on function public.resolve_plan_tier(uuid)         from public;
revoke all on function public.resolve_plan_tier(uuid)         from anon;

grant execute on function public.can_access_module(uuid, text) to authenticated;
grant execute on function public.list_accessible_modules(uuid) to authenticated;
grant execute on function public.resolve_plan_tier(uuid)       to authenticated;

-- -----------------------------------------------------------------------------
-- 6. Entitlements are derived from payment state, never chosen by the browser.
--    Table-level writes are already revoked (money write lockdown); remove the
--    permissive owner/admin ALL policy as well so a future grant cannot quietly
--    re-open self-provisioning.
-- -----------------------------------------------------------------------------
drop policy if exists business_entitlements_member_manage on public.business_entitlements;

-- -----------------------------------------------------------------------------
-- 7. Structural assertions — fail the migration loudly rather than leave a
--    half-applied gate behind.
-- -----------------------------------------------------------------------------
do $$
declare
  v_modules integer;
  v_no_status integer;
  v_jsonb integer;
begin
  select count(*) into v_modules from public.module_plan_tiers;
  if v_modules < 26 then
    raise exception 'module catalogue incomplete: % rows (expected >= 26)', v_modules;
  end if;

  select count(*) into v_no_status
  from public.module_plan_tiers t
  left join public.module_status s on s.module_key = t.module_key
  where s.module_key is null;
  if v_no_status > 0 then
    raise exception '% module(s) have no readiness row', v_no_status;
  end if;

  select count(*) into v_jsonb
  from pg_proc p
  join pg_namespace n on n.oid = p.pronamespace
  where n.nspname = 'public'
    and p.proname = 'can_access_module'
    and format_type(p.prorettype, null) = 'jsonb';
  if v_jsonb > 0 then
    raise exception 'can_access_module still returns jsonb (fail-open variant survived)';
  end if;
end $$;
