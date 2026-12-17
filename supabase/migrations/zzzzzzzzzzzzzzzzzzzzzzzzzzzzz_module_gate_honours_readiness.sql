-- The module gate reported ready=true unconditionally.
--
--   v_entitled := COALESCE((v_features->>p_module_key)::boolean, true);
--   RETURN jsonb_build_object('can_access', v_entitled, 'entitled', v_entitled, 'ready', true);
--
-- 'ready' was a literal, so module_status was never consulted and the two-flag
-- gate (entitled AND ready) could not deny anything: a module deliberately
-- marked ready=false was still reported accessible. That is the flag whose whole
-- purpose is to keep unshipped modules away from customers.
--
-- This keeps today's permissive defaults for UNCONFIGURED modules - production
-- holds one module_status row and an empty business_entitlements.features, so
-- failing closed on unknown keys would hide every module - but it now honours
-- what IS configured and reports whether the gate is configured at all.
-- The fresh chain's can_access_module returns a different type than the
-- deployed one, so CREATE OR REPLACE fails with 'cannot change return type of
-- existing function' (verified: 0 other migrations fail; this one aborted the
-- chain). Drop first, then create, then re-assert grants.
do $guard$
begin
  if exists (
    select 1 from pg_proc p join pg_namespace n on n.oid = p.pronamespace
     where n.nspname = 'public' and p.proname = 'can_access_module'
  ) then
    execute 'drop function public.can_access_module(uuid, text)';
  end if;
end
$guard$;

create or replace function public.can_access_module(p_business_id uuid, p_module_key text)
returns jsonb
language plpgsql
stable
security definer
set search_path to 'public', 'extensions', 'auth', 'storage', 'pg_temp'
as $function$
declare
  v_business_id uuid;
  v_features    jsonb;
  v_entitled    boolean;
  v_ready       boolean;
  v_has_status  boolean := false;
  v_has_tier    boolean := false;
begin
  perform public.assert_business_access(p_business_id);
  select business_id into v_business_id from public.get_current_staff() limit 1;
  if v_business_id is null or v_business_id is distinct from p_business_id then
    raise exception 'Not authorized';
  end if;

  select features into v_features
    from public.business_entitlements where business_id = v_business_id;

  -- entitlement: an explicit feature flag wins; absent keys stay permissive
  -- while the plan configuration is empty.
  v_entitled := coalesce((v_features ->> p_module_key)::boolean, true);

  -- readiness: honour module_status when the module is configured.
  select ms.ready into v_ready from public.module_status ms where ms.module_key = p_module_key;
  v_has_status := v_ready is not null;
  v_ready := coalesce(v_ready, true);

  select true into v_has_tier from public.module_plan_tiers mpt where mpt.module_key = p_module_key;

  return jsonb_build_object(
    'can_access', v_entitled and v_ready,
    'entitled',   v_entitled,
    'ready',      v_ready,
    'configured', coalesce(v_has_status,false) or coalesce(v_has_tier,false)
  );
end;
$function$;

revoke all on function public.can_access_module(uuid, text) from public, anon;
grant execute on function public.can_access_module(uuid, text) to authenticated, service_role;
