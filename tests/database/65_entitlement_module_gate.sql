-- =============================================================================
-- REGRESSION — the entitlement module gate must fail CLOSED
-- =============================================================================
-- Guards the defect fixed by
--   supabase/migrations/20261219080000_entitlement_enforcement_truth_restoration.sql
--
-- Verified live defect (2026-12-19): can_access_module / list_accessible_modules
-- had been replaced out of band with a JSONB implementation that did
--
--     v_entitled := COALESCE((v_features ->> p_module_key)::boolean, true);
--     ... 'ready', true
--
-- Reproduced as a real free-plan owner: an unknown module AND every module on a
-- free plan returned can_access = true. The two-flag gate (entitled AND ready)
-- was not enforced anywhere, and `ready` was never read from module_status.
--
-- This suite asserts the EFFECTIVE behaviour through the real functions as a
-- real member, inside one transaction that is rolled back (no residue):
--
--   1. catalogue completeness (every module has a tier + readiness row)
--   2. unknown module            -> denied          (the core fail-closed rule)
--   3. free plan                 -> foundation only
--   4. paid plan                 -> unlocks the purchased tier
--   5. readiness = false         -> denied even when paid
--   6. trial                     -> full entitlement, readiness still applies
--   7. non-member                -> refused (42501)
--   8. anon                      -> cannot execute
--
-- Run after the full migration chain:
--   psql "$DB" -v ON_ERROR_STOP=1 -f tests/database/41_entitlement_module_gate.sql
-- =============================================================================

begin;

-- ---------------------------------------------------------------------------
-- Fixtures: two tenants, one member (owner) and one outsider.
-- ---------------------------------------------------------------------------
do $fix$
declare
  v_org       uuid;
  v_biz       uuid;
  v_other_org uuid;
  v_other_biz uuid;
  v_member    uuid := gen_random_uuid();
  v_outsider  uuid := gen_random_uuid();
  v_run       text := substr(gen_random_uuid()::text, 1, 8);
begin
  insert into public.organizations (name)
  values ('entgate-co-' || v_run) returning id into v_org;
  insert into public.businesses (name, organization_id)
  values ('entgate-biz-' || v_run, v_org) returning id into v_biz;

  insert into public.organizations (name)
  values ('entgate-other-' || v_run) returning id into v_other_org;
  insert into public.businesses (name, organization_id)
  values ('entgate-other-biz-' || v_run, v_other_org) returning id into v_other_biz;

  insert into public.staff (business_id, user_id, email, name, full_name, role)
  values (v_biz, v_member, 'entgate-member-' || v_run || '@example.com', 'm', 'Member', 'owner');

  insert into public.staff (business_id, user_id, email, name, full_name, role)
  values (v_other_biz, v_outsider, 'entgate-outsider-' || v_run || '@example.com', 'o', 'Outsider', 'owner');

  -- Post-trial free plan for both tenants. `feature` is supplied because the
  -- table has two competing definitions in the chain: 028 (per-business,
  -- plan+features) and 998 (per-feature, feature NOT NULL). Whichever creates
  -- the table first decides the shape, so a fixture that omits `feature` only
  -- works on the 028 shape.
  insert into public.business_entitlements (business_id, plan, features, trial_ends_at, feature)
  values (v_biz, 'free', '{}'::jsonb, now() - interval '1 day', 'plan')
  on conflict (business_id) do update
    set plan = 'free', features = '{}'::jsonb, trial_ends_at = now() - interval '1 day';

  insert into public.business_entitlements (business_id, plan, features, trial_ends_at, feature)
  values (v_other_biz, 'free', '{}'::jsonb, now() - interval '1 day', 'plan')
  on conflict (business_id) do update
    set plan = 'free', features = '{}'::jsonb, trial_ends_at = now() - interval '1 day';

  perform set_config('entgate.biz', v_biz::text, true);
  perform set_config('entgate.other_biz', v_other_biz::text, true);
  perform set_config('entgate.member', v_member::text, true);
  perform set_config('entgate.outsider', v_outsider::text, true);
end
$fix$;

-- ---------------------------------------------------------------------------
-- 1. Catalogue completeness (privileged: config tables are readable anyway).
-- ---------------------------------------------------------------------------
do $cat$
declare
  v_no_tier   int;
  v_no_status int;
begin
  select count(*) into v_no_status
  from public.module_plan_tiers t
  left join public.module_status s on s.module_key = t.module_key
  where s.module_key is null;
  if v_no_status > 0 then
    raise exception 'FAIL: % module(s) have no readiness row', v_no_status;
  end if;

  select count(*) into v_no_tier from public.module_plan_tiers;
  if v_no_tier < 26 then
    raise exception 'FAIL: module catalogue has only % rows (expected >= 26)', v_no_tier;
  end if;

  if not exists (select 1 from public.module_plan_tiers where module_key = 'crm' and min_plan_tier = 0) then
    raise exception 'FAIL: crm is not in the foundation tier';
  end if;
  raise notice 'OK  catalogue complete (% modules)', v_no_tier;
end
$cat$;

-- ---------------------------------------------------------------------------
-- Act as the member for every behavioural assertion.
-- ---------------------------------------------------------------------------
set local role authenticated;
select set_config('request.jwt.claims',
  json_build_object('sub', current_setting('entgate.member'), 'role', 'authenticated')::text, true);
select set_config('request.jwt.claim.sub', current_setting('entgate.member'), true);

-- ---------------------------------------------------------------------------
-- 2 + 3. Free plan: unknown denied, foundation allowed, paid module denied.
-- ---------------------------------------------------------------------------
do $free$
declare
  v_biz uuid := current_setting('entgate.biz')::uuid;
  r record;
  v_set text;
begin
  -- Unknown module MUST be denied. This is the assertion that fails against the
  -- live fail-open implementation.
  select * into r from public.can_access_module(v_biz, 'totally_unknown_module_xyz');
  if r.can_access or r.entitled or r.ready then
    raise exception 'FAIL: unknown module was granted (can_access=%, entitled=%, ready=%)',
      r.can_access, r.entitled, r.ready;
  end if;
  if r.min_tier is not null then
    raise exception 'FAIL: unknown module reported a min_tier (%)', r.min_tier;
  end if;

  -- Foundation module (tier 0) is included on free.
  select * into r from public.can_access_module(v_biz, 'crm');
  if not (r.can_access and r.entitled and r.ready) then
    raise exception 'FAIL: free plan lost the foundation module crm';
  end if;
  if r.current_tier <> 0 then
    raise exception 'FAIL: free plan resolved to tier % (expected 0)', r.current_tier;
  end if;

  -- Paid module (tier 1) must be denied on free.
  select * into r from public.can_access_module(v_biz, 'finance');
  if r.can_access or r.entitled then
    raise exception 'FAIL: free plan was granted finance (tier 1)';
  end if;
  if not r.ready then
    raise exception 'FAIL: finance should be ready';
  end if;

  -- The accessible set must be exactly the foundation.
  select string_agg(module_key, ',' order by module_key) into v_set
  from public.list_accessible_modules(v_biz) where can_access;
  if v_set is distinct from 'approvals,calendar,crm,hr,projects,tasks' then
    raise exception 'FAIL: free accessible set = % (expected the foundation set)', v_set;
  end if;

  raise notice 'OK  free plan: unknown denied, foundation allowed, paid denied';
end
$free$;

-- ---------------------------------------------------------------------------
-- 4 + 5. Paid plan unlocks its tier; readiness still gates.
-- ---------------------------------------------------------------------------
reset role;
update public.business_entitlements set plan = 'team' where business_id = current_setting('entgate.biz')::uuid;
set local role authenticated;

do $team$
declare
  v_biz uuid := current_setting('entgate.biz')::uuid;
  r record;
begin
  select * into r from public.can_access_module(v_biz, 'finance');
  if not (r.can_access and r.entitled and r.ready) then
    raise exception 'FAIL: team plan cannot access finance';
  end if;
  if r.current_tier <> 2 then
    raise exception 'FAIL: team plan resolved to tier % (expected 2)', r.current_tier;
  end if;

  select * into r from public.can_access_module(v_biz, 'knowledge');
  if not r.can_access then
    raise exception 'FAIL: team plan cannot access knowledge (tier 2)';
  end if;

  -- Advanced module (tier 4) still denied on team.
  select * into r from public.can_access_module(v_biz, 'automations');
  if r.can_access or r.entitled then
    raise exception 'FAIL: team plan was granted automations (tier 4)';
  end if;

  raise notice 'OK  team plan unlocks tier 2, not tier 4';
end
$team$;

reset role;
update public.business_entitlements set plan = 'pro' where business_id = current_setting('entgate.biz')::uuid;
set local role authenticated;

do $pro$
declare
  v_biz uuid := current_setting('entgate.biz')::uuid;
  r record;
begin
  select * into r from public.can_access_module(v_biz, 'automations');
  if r.can_access then
    raise exception 'FAIL: a not-ready module was accessible on pro';
  end if;
  if not r.entitled then
    raise exception 'FAIL: pro plan should be ENTITLED to automations (tier 4)';
  end if;
  if r.ready then
    raise exception 'FAIL: automations reported ready — readiness must come from module_status';
  end if;

  select * into r from public.can_access_module(v_biz, 'finance');
  if not r.can_access then
    raise exception 'FAIL: pro plan cannot access finance';
  end if;

  raise notice 'OK  readiness gates even a paid plan (entitled but not ready)';
end
$pro$;

-- ---------------------------------------------------------------------------
-- 6. Trial grants full entitlement but does not fake readiness.
-- ---------------------------------------------------------------------------
reset role;
update public.business_entitlements
   set plan = 'free', trial_ends_at = now() + interval '2 days'
 where business_id = current_setting('entgate.biz')::uuid;
set local role authenticated;

do $trial$
declare
  v_biz uuid := current_setting('entgate.biz')::uuid;
  r record;
begin
  select * into r from public.can_access_module(v_biz, 'finance');
  if not r.can_access then
    raise exception 'FAIL: trial did not grant finance';
  end if;

  select * into r from public.can_access_module(v_biz, 'automations');
  if r.can_access then
    raise exception 'FAIL: trial bypassed the readiness gate';
  end if;
  if not r.entitled then
    raise exception 'FAIL: trial should be entitled to every catalogue module';
  end if;

  raise notice 'OK  trial grants entitlement, readiness still applies';
end
$trial$;

-- ---------------------------------------------------------------------------
-- 7. Non-member is refused (cross-tenant).
-- ---------------------------------------------------------------------------
savepoint cross_tenant;
do $cross$
declare
  v_other uuid := current_setting('entgate.other_biz')::uuid;
begin
  begin
    perform public.can_access_module(v_other, 'crm');
    raise exception 'FAIL: a non-member read another tenant''s module access';
  exception
    when insufficient_privilege then
      raise notice 'OK  non-member refused (42501)';
  end;
end
$cross$;
rollback to savepoint cross_tenant;

-- ---------------------------------------------------------------------------
-- 8. anon cannot execute the gate at all.
-- ---------------------------------------------------------------------------
do $privs$
begin
  if has_function_privilege('anon', 'public.can_access_module(uuid,text)', 'EXECUTE') then
    raise exception 'FAIL: anon can execute can_access_module';
  end if;
  if has_function_privilege('anon', 'public.list_accessible_modules(uuid)', 'EXECUTE') then
    raise exception 'FAIL: anon can execute list_accessible_modules';
  end if;
  if not has_function_privilege('authenticated', 'public.can_access_module(uuid,text)', 'EXECUTE') then
    raise exception 'FAIL: authenticated lost EXECUTE on can_access_module';
  end if;
  if not has_function_privilege('authenticated', 'public.list_accessible_modules(uuid)', 'EXECUTE') then
    raise exception 'FAIL: authenticated lost EXECUTE on list_accessible_modules';
  end if;
  raise notice 'OK  anon denied, authenticated allowed';
end
$privs$;

-- ---------------------------------------------------------------------------
-- 9. Entitlements remain server-write-only (no self-provisioning).
-- ---------------------------------------------------------------------------
do $writes$
begin
  if has_table_privilege('authenticated', 'public.business_entitlements', 'UPDATE')
     or has_table_privilege('authenticated', 'public.business_entitlements', 'INSERT')
     or has_table_privilege('authenticated', 'public.business_entitlements', 'DELETE') then
    raise exception 'FAIL: authenticated can mutate business_entitlements';
  end if;
  if exists (
    select 1 from pg_policies
    where schemaname = 'public'
      and tablename = 'business_entitlements'
      and policyname = 'business_entitlements_member_manage'
  ) then
    raise exception 'FAIL: permissive owner/admin ALL policy still present on business_entitlements';
  end if;
  raise notice 'OK  entitlements are server-write-only';
end
$writes$;

reset role;
rollback;

\echo 'ENTITLEMENT MODULE GATE: ALL CHECKS PASSED'
